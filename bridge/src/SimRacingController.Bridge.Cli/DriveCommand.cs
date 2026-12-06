using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Text;
using SimRacingController.Bridge.Core.Control;
using SimRacingController.Bridge.Core.Drive;
using SimRacingController.Bridge.Core.Telemetry;
using SimRacingController.Bridge.Gamepad;

namespace SimRacingController.Bridge.Cli;

public static class DriveCommand
{
    public static async Task RunAsync(
        IPAddress phoneIp,
        uint sessionId,
        CancellationToken cancellationToken)
    {
        using var gamepad = new VigemVirtualGamepad();
        using var controlSocket = new UdpClient(20128);
        using var telemetrySocket = new UdpClient(20127);
        using var phoneSocket = new UdpClient();
        var phoneEndpoint = new IPEndPoint(phoneIp, 20129);
        var input = new DriveInputProcessor(sessionId, TimeSpan.FromMilliseconds(250));
        var freshness = new Fh6TelemetryFreshnessEvaluator(TimeSpan.FromSeconds(1));
        Fh6Telemetry? latestTelemetry = null;
        long lastControlTimestamp = 0;
        long lastTelemetryTimestamp = 0;
        var controlsNeutral = true;
        var nextBroadcast = TimeSpan.Zero;

        Console.WriteLine("Virtual Xbox 360 controller ready.");
        Console.WriteLine($"Control input: UDP 20128, session {sessionId}.");
        Console.WriteLine("FH6 Data Out: UDP 20127. Phone dashboard: " + phoneEndpoint + '.');
        Console.WriteLine("WARNING: sessionId filters packets but is not authentication. Use a private trusted LAN only.");
        Console.WriteLine("Press Ctrl+C to stop; controls will be neutralized.");

        var controlReceive = controlSocket.ReceiveAsync(cancellationToken).AsTask();
        var telemetryReceive = telemetrySocket.ReceiveAsync(cancellationToken).AsTask();

        while (!cancellationToken.IsCancellationRequested)
        {
            var delay = Task.Delay(50, cancellationToken);
            var completed = await Task.WhenAny(controlReceive, telemetryReceive, delay);

            if (completed == controlReceive)
            {
                var result = await controlReceive;
                if (ControlFrameV1Codec.TryDecode(result.Buffer, out var frame, out _) &&
                    input.TryAccept(frame!))
                {
                    gamepad.Submit(frame!);
                    controlsNeutral = IsNeutral(frame!);
                    lastControlTimestamp = Stopwatch.GetTimestamp();
                }

                controlReceive = controlSocket.ReceiveAsync(cancellationToken).AsTask();
            }
            else if (completed == telemetryReceive)
            {
                var result = await telemetryReceive;
                if (Fh6TelemetryParser.TryParse(result.Buffer, out var telemetry, out _))
                {
                    latestTelemetry = telemetry;
                    lastTelemetryTimestamp = Stopwatch.GetTimestamp();
                }

                telemetryReceive = telemetrySocket.ReceiveAsync(cancellationToken).AsTask();
            }

            var controlAge = lastControlTimestamp == 0
                ? TimeSpan.Zero
                : Stopwatch.GetElapsedTime(lastControlTimestamp);
            if (IsNeutral(input.Evaluate(controlAge)) && !controlsNeutral)
            {
                gamepad.Neutralize();
                controlsNeutral = true;
            }

            var now = Stopwatch.GetElapsedTime(0);
            if (now >= nextBroadcast)
            {
                var telemetryAge = latestTelemetry is null
                    ? TimeSpan.Zero
                    : Stopwatch.GetElapsedTime(lastTelemetryTimestamp);
                var state = freshness.Evaluate(latestTelemetry, telemetryAge);
                var bytes = Encoding.UTF8.GetBytes(
                    TelemetryStatusJson.Serialize(latestTelemetry, state));
                await phoneSocket.SendAsync(bytes, phoneEndpoint, cancellationToken);
                nextBroadcast = now + TimeSpan.FromMilliseconds(50);
            }
        }
    }

    private static bool IsNeutral(ControlFrame frame) =>
        frame.Steering == 0 && frame.Throttle == 0 && frame.Brake == 0 && frame.Buttons == 0;
}
