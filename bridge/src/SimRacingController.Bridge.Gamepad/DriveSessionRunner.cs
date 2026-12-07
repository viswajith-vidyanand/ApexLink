using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Text;
using SimRacingController.Bridge.Core.Control;
using SimRacingController.Bridge.Core.Drive;
using SimRacingController.Bridge.Core.Telemetry;

namespace SimRacingController.Bridge.Gamepad;

/// <summary>
/// Shared live bridge engine used by the CLI and Windows desktop companion.
/// </summary>
public static class DriveSessionRunner
{
    public const int TelemetryListenPort = 20127;
    public const int ControlListenPort = 20128;
    public const int PhoneTelemetryPort = 20129;
    public const int PhoneMapCapturePort = 20130;

    public static Task RunAsync(
        IPAddress phoneIp,
        uint sessionId,
        CancellationToken cancellationToken,
        Action<string>? report = null) =>
        RunAsync(
            phoneIp,
            sessionId,
            cancellationToken,
            report,
            onStatus: null,
            captureMapPacket: null);

    public static async Task RunAsync(
        IPAddress phoneIp,
        uint sessionId,
        CancellationToken cancellationToken,
        Action<string>? report,
        Action<DriveSessionSnapshot>? onStatus,
        Func<uint, uint, byte[]?>? captureMapPacket = null)
    {
        ArgumentNullException.ThrowIfNull(phoneIp);

        using var gamepad = new VigemVirtualGamepad();
        using var controlSocket = new UdpClient(ControlListenPort);
        using var telemetrySocket = new UdpClient(TelemetryListenPort);
        using var phoneSocket = new UdpClient();
        var phoneTelemetryEndpoint = new IPEndPoint(phoneIp, PhoneTelemetryPort);
        var phoneMapEndpoint = new IPEndPoint(phoneIp, PhoneMapCapturePort);

        await RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            phoneTelemetryEndpoint,
            phoneMapEndpoint,
            sessionId,
            cancellationToken,
            report,
            onStatus,
            captureMapPacket).ConfigureAwait(false);
    }

    internal static async Task RunCoreAsync(
        IVirtualGamepad gamepad,
        UdpClient controlSocket,
        UdpClient telemetrySocket,
        UdpClient phoneSocket,
        IPEndPoint phoneTelemetryEndpoint,
        IPEndPoint phoneMapEndpoint,
        uint sessionId,
        CancellationToken cancellationToken,
        Action<string>? report = null,
        Action<DriveSessionSnapshot>? onStatus = null,
        Func<uint, uint, byte[]?>? captureMapPacket = null)
    {
        var input = new DriveInputProcessor(sessionId, TimeSpan.FromMilliseconds(250));
        var freshness = new Fh6TelemetryFreshnessEvaluator(TimeSpan.FromSeconds(1));
        Fh6Telemetry? latestTelemetry = null;
        long lastControlTimestamp = 0;
        long lastTelemetryTimestamp = 0;
        var startTimestamp = Stopwatch.GetTimestamp();
        var controlsNeutral = true;
        var nextBroadcast = TimeSpan.Zero;
        var nextMapBroadcast = TimeSpan.Zero;
        var nextStatusPublish = TimeSpan.Zero;
        var nextSendWarning = TimeSpan.Zero;
        var nextCaptureWarning = TimeSpan.Zero;

        ulong acceptedPackets = 0;
        ulong ignoredPackets = 0;
        ulong mapFramesSent = 0;
        uint mapSequence = 0;
        double lastSteering = 0;
        double lastThrottle = 0;
        double lastBrake = 0;
        uint lastButtons = 0;

        Report("Virtual Xbox 360 controller ready.");
        Report($"Control input: UDP {GetPort(controlSocket, ControlListenPort)}, session {sessionId}.");
        Report($"FH6 Data Out: UDP {GetPort(telemetrySocket, TelemetryListenPort)}. Phone dashboard: {phoneTelemetryEndpoint}.");
        if (captureMapPacket is not null)
        {
            Report($"Mini-map capture stream: UDP {phoneMapEndpoint.Port} at 4 Hz.");
        }
        Report("WARNING: sessionId filters packets but is not authentication. Use a private trusted LAN only.");
        Report("Press Ctrl+C or Stop to end; controls will be neutralized.");

        var controlReceive = controlSocket.ReceiveAsync(cancellationToken).AsTask();
        var telemetryReceive = telemetrySocket.ReceiveAsync(cancellationToken).AsTask();
        var tickDelay = Task.Delay(50, cancellationToken);

        while (true)
        {
            cancellationToken.ThrowIfCancellationRequested();
            var completed = await Task.WhenAny(controlReceive, telemetryReceive, tickDelay).ConfigureAwait(false);
            cancellationToken.ThrowIfCancellationRequested();

            if (completed == controlReceive)
            {
                var result = await controlReceive.ConfigureAwait(false);
                if (ControlFrameV1Codec.TryDecode(result.Buffer, out var frame, out _) &&
                    input.TryAccept(frame!))
                {
                    gamepad.Submit(frame!);
                    acceptedPackets++;
                    lastSteering = frame!.Steering;
                    lastThrottle = frame.Throttle;
                    lastBrake = frame.Brake;
                    lastButtons = frame.Buttons;
                    controlsNeutral = IsNeutral(frame);
                    lastControlTimestamp = Stopwatch.GetTimestamp();
                }
                else
                {
                    ignoredPackets++;
                }

                controlReceive = controlSocket.ReceiveAsync(cancellationToken).AsTask();
            }
            else if (completed == telemetryReceive)
            {
                var result = await telemetryReceive.ConfigureAwait(false);
                if (Fh6TelemetryParser.TryParse(result.Buffer, out var telemetry, out _))
                {
                    latestTelemetry = telemetry;
                    lastTelemetryTimestamp = Stopwatch.GetTimestamp();
                }

                telemetryReceive = telemetrySocket.ReceiveAsync(cancellationToken).AsTask();
            }
            else if (completed == tickDelay)
            {
                tickDelay = Task.Delay(50, cancellationToken);
            }

            var controlAge = lastControlTimestamp == 0
                ? TimeSpan.Zero
                : Stopwatch.GetElapsedTime(lastControlTimestamp);
            if (IsNeutral(input.Evaluate(controlAge)) && !controlsNeutral)
            {
                gamepad.Neutralize();
                controlsNeutral = true;
                lastSteering = 0;
                lastThrottle = 0;
                lastBrake = 0;
                lastButtons = 0;
            }

            var now = Stopwatch.GetElapsedTime(startTimestamp);
            var telemetryAge = latestTelemetry is null
                ? TimeSpan.Zero
                : Stopwatch.GetElapsedTime(lastTelemetryTimestamp);
            var state = freshness.Evaluate(latestTelemetry, telemetryAge);

            if (now >= nextBroadcast)
            {
                var bytes = Encoding.UTF8.GetBytes(
                    TelemetryStatusJson.Serialize(latestTelemetry, state));
                try
                {
                    await phoneSocket.SendAsync(bytes, phoneTelemetryEndpoint, cancellationToken).ConfigureAwait(false);
                }
                catch (SocketException ex) when (!cancellationToken.IsCancellationRequested)
                {
                    if (now >= nextSendWarning)
                    {
                        Report($"Dashboard telemetry send failed ({ex.SocketErrorCode}); controller remains active.");
                        nextSendWarning = now + TimeSpan.FromSeconds(5);
                    }
                }

                nextBroadcast = now + TimeSpan.FromMilliseconds(50);
            }

            if (captureMapPacket is not null && now >= nextMapBroadcast)
            {
                nextMapBroadcast = now + TimeSpan.FromMilliseconds(250);
                try
                {
                    var packet = captureMapPacket(sessionId, ++mapSequence);
                    if (packet is { Length: > 0 })
                    {
                        await phoneSocket.SendAsync(packet, phoneMapEndpoint, cancellationToken).ConfigureAwait(false);
                        mapFramesSent++;
                    }
                }
                catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
                {
                    throw;
                }
                catch (Exception ex)
                {
                    if (now >= nextCaptureWarning)
                    {
                        Report($"Mini-map capture skipped ({ex.Message}); controller remains active.");
                        nextCaptureWarning = now + TimeSpan.FromSeconds(5);
                    }
                }
            }

            if (onStatus is not null && now >= nextStatusPublish)
            {
                var live = state == Fh6TelemetryFreshness.Live && latestTelemetry is not null;
                onStatus(new DriveSessionSnapshot(
                    ControlPacketsAccepted: acceptedPackets,
                    ControlPacketsIgnored: ignoredPackets,
                    Steering: lastSteering,
                    Throttle: lastThrottle,
                    Brake: lastBrake,
                    Buttons: lastButtons,
                    ControlsNeutral: controlsNeutral,
                    TelemetryState: state,
                    Rpm: live ? latestTelemetry!.CurrentEngineRpm : null,
                    Gear: live ? Fh6GearFormatter.Format(latestTelemetry!.Gear) : null,
                    SpeedKph: live ? latestTelemetry!.SpeedMetersPerSecond * 3.6f : null,
                    MapFramesSent: mapFramesSent));
                nextStatusPublish = now + TimeSpan.FromMilliseconds(100);
            }
        }

        void Report(string message) => report?.Invoke(message);
    }

    private static int GetPort(UdpClient socket, int fallback) =>
        socket.Client.LocalEndPoint is IPEndPoint endpoint ? endpoint.Port : fallback;

    private static bool IsNeutral(ControlFrame frame) =>
        frame.Steering == 0 && frame.Throttle == 0 && frame.Brake == 0 && frame.Buttons == 0;
}
