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

    private static int _testPatternRequested;

    /// <summary>
    /// Queues a 600ms steering sweep on the virtual gamepad so the
    /// desktop "Test Rumble" button visibly exercises the output while
    /// a session is running (watch it in joy.cpl).
    /// </summary>
    public static void RequestTestPattern() =>
        Interlocked.Exchange(ref _testPatternRequested, 1);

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
        // The control socket is intentionally still bound to any interface in
        // this slice; RunCoreAsync's configured-phone source filter is the
        // control. Binding it to the selected laptop LAN IP is future work.
        using var controlSocket = new UdpClient(ControlListenPort);
        using var telemetrySocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, TelemetryListenPort));
        using var phoneSocket = new UdpClient();
        var phoneTelemetryEndpoint = new IPEndPoint(phoneIp, PhoneTelemetryPort);
        var phoneMapEndpoint = new IPEndPoint(phoneIp, PhoneMapCapturePort);

        UdpClient? discoverySocket = null;
        try
        {
            discoverySocket = new UdpClient(
                new IPEndPoint(IPAddress.Any, DiscoveryResponder.DiscoveryPort));
        }
        catch (SocketException)
        {
            // Another bridge instance already owns discovery; pairing by
            // QR/manual IP still works.
        }

        using var discoveryCts =
            CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        var discoveryTask = discoverySocket is null
            ? Task.CompletedTask
            : DiscoveryResponder.RunAsync(
                discoverySocket,
                sessionId,
                Environment.MachineName,
                discoveryCts.Token);
        if (discoverySocket is not null)
        {
            report?.Invoke(
                $"LAN discovery: UDP {DiscoveryResponder.DiscoveryPort} (phone LAN Scan tab).");
        }

        try
        {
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
        finally
        {
            discoveryCts.Cancel();
            discoverySocket?.Dispose();
            try
            {
                await discoveryTask.ConfigureAwait(false);
            }
            catch (OperationCanceledException)
            {
                // Expected on shutdown.
            }
        }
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
        ulong telemetryPacketsReceived = 0;
        var testPatternEnd = TimeSpan.Zero;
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
        Report("Ctrl+C or Stop ends the session; controls will be neutralized.");

        var controlReceive = controlSocket.ReceiveAsync(cancellationToken).AsTask();
        var telemetryReceive = telemetrySocket.ReceiveAsync(cancellationToken).AsTask();
        var tickDelay = Task.Delay(50, cancellationToken);
        Task<byte[]?>? mapCaptureTask = null;
        // QR pairing: the first valid-session control packet teaches us the
        // phone's real source IP (used for telemetry return traffic); after
        // that, only that source is accepted for this session.
        IPAddress? pairedPhoneAddress = null;

        while (true)
        {
            cancellationToken.ThrowIfCancellationRequested();
            var tickElapsed = false;
            var completed = await Task.WhenAny(controlReceive, telemetryReceive, tickDelay).ConfigureAwait(false);
            cancellationToken.ThrowIfCancellationRequested();

            if (completed == controlReceive)
            {
                var result = await controlReceive.ConfigureAwait(false);
                var sourceAddress = result.RemoteEndPoint.Address;
                var sourceAllowed =
                    pairedPhoneAddress is null || sourceAddress.Equals(pairedPhoneAddress);
                if (sourceAllowed &&
                    ControlFrameV1Codec.TryDecode(result.Buffer, out var frame, out _) &&
                    input.TryAccept(frame!))
                {
                    if (pairedPhoneAddress is null)
                    {
                        pairedPhoneAddress = sourceAddress;
                        phoneTelemetryEndpoint =
                            new IPEndPoint(sourceAddress, phoneTelemetryEndpoint.Port);
                        phoneMapEndpoint =
                            new IPEndPoint(sourceAddress, phoneMapEndpoint.Port);
                        Report($"Paired phone {sourceAddress} (telemetry will be sent here).");
                    }

                    if (Interlocked.Exchange(ref _testPatternRequested, 0) == 1)
                    {
                        testPatternEnd =
                            Stopwatch.GetElapsedTime(startTimestamp) +
                            TimeSpan.FromMilliseconds(600);
                    }

                    var submitNow = Stopwatch.GetElapsedTime(startTimestamp);
                    var submitFrame = frame!;
                    if (submitNow < testPatternEnd)
                    {
                        var phase = (int)(submitNow.TotalMilliseconds / 150) % 2 == 0
                            ? 0.6
                            : -0.6;
                        submitFrame = new ControlFrame(
                            frame!.Sequence,
                            frame.SessionId,
                            frame.TimestampMs,
                            steering: phase,
                            throttle: frame.Throttle,
                            brake: frame.Brake,
                            buttons: frame.Buttons);
                    }

                    gamepad.Submit(submitFrame);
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
                if (IPAddress.IsLoopback(result.RemoteEndPoint.Address) &&
                    Fh6TelemetryParser.TryParse(result.Buffer, out var telemetry, out _))
                {
                    latestTelemetry = telemetry;
                    lastTelemetryTimestamp = Stopwatch.GetTimestamp();
                    telemetryPacketsReceived++;
                }

                telemetryReceive = telemetrySocket.ReceiveAsync(cancellationToken).AsTask();
            }
            else if (completed == tickDelay)
            {
                tickDelay = Task.Delay(50, cancellationToken);
                tickElapsed = true;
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

            if (tickElapsed)
            {
                if (mapCaptureTask is { IsCompleted: true })
                {
                    try
                    {
                        var packet = await mapCaptureTask.ConfigureAwait(false);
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
                    finally
                    {
                        mapCaptureTask = null;
                    }
                }

                if (captureMapPacket is not null && mapCaptureTask is null && now >= nextMapBroadcast)
                {
                    var capture = captureMapPacket;
                    nextMapBroadcast = now + TimeSpan.FromMilliseconds(250);
                    var captureSequence = ++mapSequence;
                    mapCaptureTask = Task.Run(() => capture(sessionId, captureSequence));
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
                    MapFramesSent: mapFramesSent,
                    PairedPhoneAddress: pairedPhoneAddress?.ToString(),
                    ControlAgeSeconds: lastControlTimestamp == 0
                        ? null
                        : Stopwatch.GetElapsedTime(lastControlTimestamp).TotalSeconds,
                    TelemetryAgeSeconds: latestTelemetry is null
                        ? null
                        : Stopwatch.GetElapsedTime(lastTelemetryTimestamp).TotalSeconds,
                    TelemetryPacketsReceived: telemetryPacketsReceived));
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
