using System.Diagnostics;
using System.Globalization;
using System.Net;
using System.Net.Sockets;
using SimRacingController.Bridge.Cli;
using SimRacingController.Bridge.Core.Telemetry;
using SimRacingController.Bridge.Gamepad;

const int defaultPort = 20127;
var staleTimeout = TimeSpan.FromSeconds(1);
var statusInterval = TimeSpan.FromMilliseconds(250);
var liveOutputInterval = TimeSpan.FromMilliseconds(200);

if (args.Length == 1 && string.Equals(args[0], "gamepad-smoke", StringComparison.OrdinalIgnoreCase))
{
    return await RunGamepadSmokeAsync();
}

if (args.Length > 0 && string.Equals(args[0], "drive", StringComparison.OrdinalIgnoreCase))
{
    if (args.Length != 3 ||
        !IPAddress.TryParse(args[1], out var phoneIp) ||
        !uint.TryParse(args[2], out var sessionId) ||
        sessionId == 0)
    {
        Console.Error.WriteLine("Usage: SimRacingController.Bridge.Cli drive <phoneIp> <sessionId>");
        Console.Error.WriteLine("sessionId must be a nonzero unsigned 32-bit integer.");
        return 2;
    }

    using var driveCancellation = new CancellationTokenSource();
    Console.CancelKeyPress += (_, eventArgs) =>
    {
        eventArgs.Cancel = true;
        driveCancellation.Cancel();
    };

    try
    {
        await DriveCommand.RunAsync(phoneIp, sessionId, driveCancellation.Token);
    }
    catch (OperationCanceledException) when (driveCancellation.IsCancellationRequested)
    {
        Console.WriteLine("Drive session stopped; controls neutralized.");
    }

    return 0;
}

var port = defaultPort;
if (args.Length > 1 ||
    (args.Length == 1 &&
     (!int.TryParse(args[0], NumberStyles.None, CultureInfo.InvariantCulture, out port) ||
      port is < 1 or > 65535)))
{
    Console.Error.WriteLine("Usage: SimRacingController.Bridge.Cli [port] | gamepad-smoke | drive <phoneIp> <sessionId>");
    Console.Error.WriteLine($"Default port: {defaultPort}. Valid ports: 1-65535.");
    Console.Error.WriteLine("gamepad-smoke runs a finite virtual Xbox 360 controller verification sequence.");
    return 2;
}

using var cancellation = new CancellationTokenSource();
Console.CancelKeyPress += (_, eventArgs) =>
{
    eventArgs.Cancel = true;
    cancellation.Cancel();
};

try
{
    await ListenAsync(port, cancellation.Token);
}
catch (OperationCanceledException) when (cancellation.IsCancellationRequested)
{
    Console.WriteLine("FH6 telemetry listener stopped.");
}

return 0;

async Task ListenAsync(int listenPort, CancellationToken cancellationToken)
{
    using var udpClient = new UdpClient(listenPort);
    var freshness = new Fh6TelemetryFreshnessEvaluator(staleTimeout);
    Fh6Telemetry? latest = null;
    long lastReceivedTimestamp = 0;
    Fh6TelemetryFreshness? lastReportedState = null;
    var nextLiveOutput = TimeSpan.Zero;
    var nextErrorOutput = TimeSpan.Zero;

    Console.WriteLine($"Listening for FH6 telemetry on UDP {listenPort}. Press Ctrl+C to stop.");
    ReportStatus();

    var receiveTask = udpClient.ReceiveAsync(cancellationToken).AsTask();

    while (!cancellationToken.IsCancellationRequested)
    {
        try
        {
            var result = await receiveTask.WaitAsync(statusInterval, cancellationToken);
            receiveTask = udpClient.ReceiveAsync(cancellationToken).AsTask();
            var now = Stopwatch.GetElapsedTime(0);

            if (!Fh6TelemetryParser.TryParse(result.Buffer, out var telemetry, out var error))
            {
                if (now >= nextErrorOutput)
                {
                    Console.WriteLine($"Ignored invalid packet from {result.RemoteEndPoint}: {error}");
                    nextErrorOutput = now + TimeSpan.FromSeconds(2);
                }

                continue;
            }

            latest = telemetry!;
            lastReceivedTimestamp = Stopwatch.GetTimestamp();
            ReportStatus();

            var state = freshness.Evaluate(latest, TimeSpan.Zero);
            if (state == Fh6TelemetryFreshness.Live && now >= nextLiveOutput)
            {
                Console.WriteLine(string.Format(
                    CultureInfo.InvariantCulture,
                    "LIVE | RPM {0,7:F0} | Gear {1,3} | Speed {2,6:F1} m/s ({3,6:F1} km/h)",
                    latest.CurrentEngineRpm,
                    Fh6GearFormatter.Format(latest.Gear),
                    latest.SpeedMetersPerSecond,
                    latest.SpeedMetersPerSecond * 3.6f));
                nextLiveOutput = now + liveOutputInterval;
            }
        }
        catch (TimeoutException)
        {
            ReportStatus();
        }
    }

    void ReportStatus()
    {
        var age = latest is null
            ? TimeSpan.Zero
            : Stopwatch.GetElapsedTime(lastReceivedTimestamp);
        var state = freshness.Evaluate(latest, age);

        if (state == lastReportedState)
        {
            return;
        }

        lastReportedState = state;
        switch (state)
        {
            case Fh6TelemetryFreshness.Unavailable:
                Console.WriteLine("UNAVAILABLE | No valid FH6 telemetry packet received.");
                break;
            case Fh6TelemetryFreshness.NotRacingOrPaused:
                Console.WriteLine("NOT RACING/PAUSED | FH6 reports IsRaceOn = 0.");
                break;
            case Fh6TelemetryFreshness.Stale:
                Console.WriteLine($"STALE | No valid packet for more than {staleTimeout.TotalSeconds:F1} s.");
                break;
            case Fh6TelemetryFreshness.Live:
                break;
        }
    }
}

async Task<int> RunGamepadSmokeAsync()
{
    try
    {
        using var gamepad = new VigemVirtualGamepad();
        Console.WriteLine("Virtual Xbox 360 controller connected through ViGEmBus.");
        Console.WriteLine("Smoke sequence: center (750 ms) -> 25% steering + 20% throttle (750 ms) -> neutral.");
        await GamepadSmokeRunner.RunAsync(gamepad);
        Console.WriteLine("Gamepad smoke complete; controls neutralized. Controller will disconnect on exit.");
        return 0;
    }
    catch (Exception exception)
    {
        Console.Error.WriteLine($"Gamepad smoke failed: {exception.GetType().Name}: {exception.Message}");
        return 1;
    }
}
