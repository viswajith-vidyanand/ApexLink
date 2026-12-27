using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using SimRacingController.Bridge.Core.Control;
using SimRacingController.Bridge.Core.Drive;
using SimRacingController.Bridge.Core.Telemetry;
using SimRacingController.Bridge.Gamepad;

namespace SimRacingController.Bridge.Tests;

public sealed class DriveSessionRunnerTests
{
    [Fact]
    public async Task RunCoreAsync_ForwardsControlNeutralizesOnTimeoutAndStreamsTelemetry()
    {
        var gamepad = new RecordingVirtualGamepad();
        using var controlSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var telemetrySocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneSocket = new UdpClient();
        using var phoneTelemetryReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneMapReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient();
        using var cancellation = new CancellationTokenSource();

        var controlPort = ((IPEndPoint)controlSocket.Client.LocalEndPoint!).Port;
        var telemetryPort = ((IPEndPoint)telemetrySocket.Client.LocalEndPoint!).Port;
        var phoneTelemetryEndpoint = (IPEndPoint)phoneTelemetryReceiver.Client.LocalEndPoint!;
        var phoneMapEndpoint = (IPEndPoint)phoneMapReceiver.Client.LocalEndPoint!;

        var runnerTask = DriveSessionRunner.RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            phoneTelemetryEndpoint,
            phoneMapEndpoint,
            sessionId: 42,
            cancellation.Token,
            captureMapPacket: (sid, seq) => MapCapturePacketV1.Encode(sid, seq, [0xFF, 0xD8, 0xFF, 0xD9], lightsOn: true));

        var controlBytes = ControlFrameV1Codec.Encode(new ControlFrame(
            sequence: 10,
            sessionId: 42,
            timestampMs: 1,
            steering: 0.5,
            throttle: 0.75,
            brake: 0,
            buttons: (uint)ControlButtons.A));
        var wrongSessionBytes = ControlFrameV1Codec.Encode(new ControlFrame(
            sequence: 99,
            sessionId: 999,
            timestampMs: 2,
            steering: -1,
            throttle: 1,
            brake: 1,
            buttons: 0));
        var fh6Bytes = Fh6PacketFactory.CreateValidPacket();

        await sender.SendAsync(wrongSessionBytes, new IPEndPoint(IPAddress.Loopback, controlPort));
        await sender.SendAsync(controlBytes, new IPEndPoint(IPAddress.Loopback, controlPort));
        await sender.SendAsync(fh6Bytes, new IPEndPoint(IPAddress.Loopback, telemetryPort));

        var liveDoc = await ReceiveLiveTelemetryAsync(phoneTelemetryReceiver, TimeSpan.FromSeconds(3));
        var mapResult = await phoneMapReceiver.ReceiveAsync().WaitAsync(TimeSpan.FromSeconds(3));

        // Wait past the 250 ms control fail-safe timeout to verify automatic neutralization.
        var deadline = DateTime.UtcNow + TimeSpan.FromSeconds(3);
        while (gamepad.NeutralizeCount == 0 && DateTime.UtcNow < deadline)
        {
            await Task.Delay(30);
        }

        cancellation.Cancel();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => runnerTask);

        Assert.Single(gamepad.Frames);
        Assert.Equal(0.5, gamepad.Frames[0].Steering, 3);
        Assert.Equal((uint)ControlButtons.A, gamepad.Frames[0].Buttons);
        Assert.True(gamepad.NeutralizeCount >= 1);

        Assert.Equal("live", liveDoc.RootElement.GetProperty("status").GetString());
        Assert.Equal("5", liveDoc.RootElement.GetProperty("gear").GetString());
        liveDoc.Dispose();

        Assert.True(MapCapturePacketV1.TryDecode(mapResult.Buffer, out var mapFrame, out _));
        Assert.Equal(42u, mapFrame!.SessionId);
        Assert.True(mapFrame.LightsOn);
    }

    [Fact]
    public async Task RunCoreAsync_ForwardsGameRumbleToPhone()
    {
        var gamepad = new RecordingVirtualGamepad();
        using var controlSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var telemetrySocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneSocket = new UdpClient();
        using var phoneTelemetryReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneMapReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient();
        using var cancellation = new CancellationTokenSource();

        var controlPort = ((IPEndPoint)controlSocket.Client.LocalEndPoint!).Port;
        var phoneTelemetryEndpoint = (IPEndPoint)phoneTelemetryReceiver.Client.LocalEndPoint!;
        var phoneMapEndpoint = (IPEndPoint)phoneMapReceiver.Client.LocalEndPoint!;

        var runnerTask = DriveSessionRunner.RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            phoneTelemetryEndpoint,
            phoneMapEndpoint,
            sessionId: 42,
            cancellation.Token);

        try
        {
            var controlBytes = ControlFrameV1Codec.Encode(new ControlFrame(
                sequence: 10,
                sessionId: 42,
                timestampMs: 1,
                steering: 0,
                throttle: 0,
                brake: 0,
                buttons: 0));
            await sender.SendAsync(controlBytes, new IPEndPoint(IPAddress.Loopback, controlPort));
            await WaitUntilAsync(
                () => gamepad.Frames.Count >= 1,
                TimeSpan.FromSeconds(3),
                "control frame was not forwarded");

            gamepad.RaiseFeedback(200, 40);

            using var receiveCts = new CancellationTokenSource(TimeSpan.FromSeconds(3));
            JsonDocument? rumbleDoc = null;
            while (rumbleDoc is null)
            {
                var datagram = await phoneTelemetryReceiver.ReceiveAsync(receiveCts.Token);
                using var candidate = JsonDocument.Parse(datagram.Buffer);
                if (candidate.RootElement.TryGetProperty("type", out var typeElement) &&
                    typeElement.GetString() == "rumble")
                {
                    rumbleDoc = JsonDocument.Parse(datagram.Buffer);
                }
            }

            Assert.Equal(200, rumbleDoc.RootElement.GetProperty("large").GetInt32());
            Assert.Equal(40, rumbleDoc.RootElement.GetProperty("small").GetInt32());
            rumbleDoc.Dispose();
        }
        finally
        {
            cancellation.Cancel();
        }

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => runnerTask);
    }

    [Fact]
    public async Task RunCoreAsync_PauseNeutralizesAndDropsControlUntilResumed()
    {
        var gamepad = new RecordingVirtualGamepad();
        using var controlSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var telemetrySocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneSocket = new UdpClient();
        using var phoneTelemetryReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneMapReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient();
        using var cancellation = new CancellationTokenSource();

        var controlPort = ((IPEndPoint)controlSocket.Client.LocalEndPoint!).Port;
        var runnerTask = DriveSessionRunner.RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            (IPEndPoint)phoneTelemetryReceiver.Client.LocalEndPoint!,
            (IPEndPoint)phoneMapReceiver.Client.LocalEndPoint!,
            sessionId: 42,
            cancellation.Token);

        var activeFrame = ControlFrameV1Codec.Encode(new ControlFrame(
            sequence: 1,
            sessionId: 42,
            timestampMs: 1,
            steering: 0.6,
            throttle: 0.8,
            brake: 0,
            buttons: 0));
        await sender.SendAsync(activeFrame, new IPEndPoint(IPAddress.Loopback, controlPort));
        await WaitUntilAsync(() => gamepad.Frames.Count == 1, TimeSpan.FromSeconds(3), "initial frame forwarded");

        DriveSessionRunner.SetPaused(true);
        await WaitUntilAsync(() => gamepad.NeutralizeCount >= 1, TimeSpan.FromSeconds(3), "paused bridge neutralized gamepad");

        var ignoredWhilePaused = ControlFrameV1Codec.Encode(new ControlFrame(
            sequence: 2,
            sessionId: 42,
            timestampMs: 2,
            steering: -0.9,
            throttle: 1.0,
            brake: 0,
            buttons: 0));
        await sender.SendAsync(ignoredWhilePaused, new IPEndPoint(IPAddress.Loopback, controlPort));
        await Task.Delay(120);
        Assert.Single(gamepad.Frames);

        DriveSessionRunner.SetPaused(false);
        var resumedFrame = ControlFrameV1Codec.Encode(new ControlFrame(
            sequence: 3,
            sessionId: 42,
            timestampMs: 3,
            steering: -0.35,
            throttle: 0.4,
            brake: 0,
            buttons: 0));
        await sender.SendAsync(resumedFrame, new IPEndPoint(IPAddress.Loopback, controlPort));
        await WaitUntilAsync(() => gamepad.Frames.Count == 2, TimeSpan.FromSeconds(3), "resumed frame forwarded");
        Assert.Equal(-0.35, gamepad.Frames[1].Steering, 3);

        cancellation.Cancel();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => runnerTask);
        Assert.False(DriveSessionRunner.IsPaused);
    }

    [Fact]
    public void IsLocalTelemetrySource_AcceptsLoopbackAndLocalRejectsForeign()
    {
        var local = new HashSet<IPAddress>
        {
            IPAddress.Loopback,
            IPAddress.Parse("192.168.1.10"),
        };

        Assert.True(DriveSessionRunner.IsLocalTelemetrySource(IPAddress.Loopback, local));
        Assert.True(DriveSessionRunner.IsLocalTelemetrySource(IPAddress.IPv6Loopback, local));
        Assert.True(DriveSessionRunner.IsLocalTelemetrySource(IPAddress.Loopback.MapToIPv6(), local));
        Assert.True(DriveSessionRunner.IsLocalTelemetrySource(IPAddress.Parse("192.168.1.10"), local));
        Assert.True(DriveSessionRunner.IsLocalTelemetrySource(IPAddress.Parse("192.168.1.10").MapToIPv6(), local));
        Assert.False(DriveSessionRunner.IsLocalTelemetrySource(IPAddress.Parse("8.8.8.8"), local));
        Assert.False(DriveSessionRunner.IsLocalTelemetrySource(IPAddress.Parse("2001:4860:4860::8888"), local));
    }

    [Fact]
    public async Task RunCoreAsync_PairsFirstPhoneSourceIgnoresOtherControlSourcesAndAcceptsLocalTelemetry()
    {
        var gamepad = new RecordingVirtualGamepad();
        using var controlSocket = new UdpClient(new IPEndPoint(IPAddress.Any, 0));
        using var telemetrySocket = new UdpClient(new IPEndPoint(IPAddress.Any, 0));
        using var phoneSocket = new UdpClient();
        using var phoneTelemetryReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneMapReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient();
        using var cancellation = new CancellationTokenSource();

        var snapshots = new List<DriveSessionSnapshot>();
        var snapshotsLock = new object();
        List<DriveSessionSnapshot> SnapshotCopy()
        {
            lock (snapshotsLock)
            {
                return [.. snapshots];
            }
        }

        var controlPort = ((IPEndPoint)controlSocket.Client.LocalEndPoint!).Port;
        var telemetryPort = ((IPEndPoint)telemetrySocket.Client.LocalEndPoint!).Port;
        var phoneTelemetryEndpoint = (IPEndPoint)phoneTelemetryReceiver.Client.LocalEndPoint!;
        var phoneMapEndpoint = (IPEndPoint)phoneMapReceiver.Client.LocalEndPoint!;

        var runnerTask = DriveSessionRunner.RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            phoneTelemetryEndpoint,
            phoneMapEndpoint,
            sessionId: 42,
            cancellationToken: cancellation.Token,
            report: null,
            onStatus: snapshot =>
            {
                lock (snapshotsLock)
                {
                    snapshots.Add(snapshot);
                }
            },
            captureMapPacket: null);

        try
        {
            // The paired phone sends first (loopback in this test) and is accepted.
            var controlBytes = ControlFrameV1Codec.Encode(new ControlFrame(
                sequence: 10,
                sessionId: 42,
                timestampMs: 2,
                steering: 0.5,
                throttle: 0.75,
                brake: 0,
                buttons: (uint)ControlButtons.A));
            await sender.SendAsync(controlBytes, new IPEndPoint(IPAddress.Loopback, controlPort));

            await WaitUntilAsync(
                () => gamepad.Frames.Count == 1,
                TimeSpan.FromSeconds(3),
                "paired-phone control frame was not forwarded");

            var nonLoopbackAddress = FindNonLoopbackLocalAddress();
            using var wrongSourceSender = nonLoopbackAddress is null
                ? null
                : new UdpClient(new IPEndPoint(nonLoopbackAddress, 0));

            if (nonLoopbackAddress is not null && wrongSourceSender is not null)
            {
                var wrongSourceControlBytes = ControlFrameV1Codec.Encode(new ControlFrame(
                    sequence: 99,
                    sessionId: 42,
                    timestampMs: 1,
                    steering: -1,
                    throttle: 1,
                    brake: 1,
                    buttons: 0));
                await wrongSourceSender.SendAsync(
                    wrongSourceControlBytes,
                    new IPEndPoint(nonLoopbackAddress, controlPort));
                await wrongSourceSender.SendAsync(
                    Fh6PacketFactory.CreateValidPacket(),
                    new IPEndPoint(nonLoopbackAddress, telemetryPort));
                await Task.Delay(400);

                // Control from the unpaired source is ignored, but FH6
                // telemetry from this PC's own LAN address (game Data Out
                // pointed at the LAN IP instead of 127.0.0.1) is accepted.
                Assert.Single(gamepad.Frames);
                await WaitUntilAsync(
                    () => SnapshotCopy().Any(s =>
                        s.TelemetryState == Fh6TelemetryFreshness.Live),
                    TimeSpan.FromSeconds(3),
                    "LAN-address FH6 telemetry did not become live");
                Assert.Contains(
                    SnapshotCopy(),
                    s => s.ControlPacketsIgnored >= 1);
            }

            await sender.SendAsync(
                Fh6PacketFactory.CreateValidPacket(),
                new IPEndPoint(IPAddress.Loopback, telemetryPort));

            await WaitUntilAsync(
                () => SnapshotCopy().Any(s =>
                    s.TelemetryState == Fh6TelemetryFreshness.Live),
                TimeSpan.FromSeconds(3),
                "loopback FH6 telemetry did not become live");

            var latestSnapshot = SnapshotCopy().Last();
            Assert.Equal("127.0.0.1", latestSnapshot.PairedPhoneAddress);
            Assert.True(latestSnapshot.TelemetryPacketsReceived >= 1);
            Assert.NotNull(latestSnapshot.ControlAgeSeconds);
            Assert.True(latestSnapshot.ControlAgeSeconds < 5);
            Assert.NotNull(latestSnapshot.TelemetryAgeSeconds);

            Assert.Equal(0.5, gamepad.Frames[0].Steering, 3);
        }
        finally
        {
            cancellation.Cancel();
        }

        await Assert.ThrowsAnyAsync<OperationCanceledException>(
            () => runnerTask.WaitAsync(TimeSpan.FromSeconds(3)));
    }

    [Fact]
    public async Task RunCoreAsync_SlowMapCaptureDoesNotBlockNeutralization()
    {
        var gamepad = new RecordingVirtualGamepad();
        using var controlSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var telemetrySocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneSocket = new UdpClient();
        using var phoneTelemetryReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneMapReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient();
        using var cancellation = new CancellationTokenSource();
        using var captureEntered = new ManualResetEventSlim(false);
        using var releaseCapture = new ManualResetEventSlim(false);

        var captureCalls = 0;
        var captureReturned = false;
        Func<uint, uint, byte[]?> slowCapture = (sid, seq) =>
        {
            Interlocked.Increment(ref captureCalls);
            captureEntered.Set();
            releaseCapture.Wait(TimeSpan.FromSeconds(10));
            Volatile.Write(ref captureReturned, true);
            return MapCapturePacketV1.Encode(sid, seq, [0xFF, 0xD8, 0xFF, 0xD9], lightsOn: true);
        };

        var controlPort = ((IPEndPoint)controlSocket.Client.LocalEndPoint!).Port;
        var phoneTelemetryEndpoint = (IPEndPoint)phoneTelemetryReceiver.Client.LocalEndPoint!;
        var phoneMapEndpoint = (IPEndPoint)phoneMapReceiver.Client.LocalEndPoint!;

        var runnerTask = DriveSessionRunner.RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            phoneTelemetryEndpoint,
            phoneMapEndpoint,
            sessionId: 42,
            cancellationToken: cancellation.Token,
            captureMapPacket: slowCapture);

        try
        {
            var controlBytes = ControlFrameV1Codec.Encode(new ControlFrame(
                sequence: 10,
                sessionId: 42,
                timestampMs: 1,
                steering: 0.5,
                throttle: 0.75,
                brake: 0,
                buttons: 0));
            await sender.SendAsync(controlBytes, new IPEndPoint(IPAddress.Loopback, controlPort));

            await WaitUntilAsync(
                () => gamepad.Frames.Count == 1,
                TimeSpan.FromSeconds(3),
                "control frame was not forwarded before slow capture");
            Assert.True(
                captureEntered.Wait(TimeSpan.FromSeconds(3)),
                "slow map capture was not started");

            await WaitUntilAsync(
                () => gamepad.NeutralizeCount >= 1,
                TimeSpan.FromSeconds(3),
                "slow map capture blocked fail-safe neutralization");

            Assert.False(Volatile.Read(ref captureReturned));
            Assert.False(runnerTask.IsCompleted);

            await Task.Delay(600);
            Assert.Equal(1, Volatile.Read(ref captureCalls));
            Assert.False(runnerTask.IsCompleted);
        }
        finally
        {
            releaseCapture.Set();
            cancellation.Cancel();
        }

        await Assert.ThrowsAnyAsync<OperationCanceledException>(
            () => runnerTask.WaitAsync(TimeSpan.FromSeconds(3)));
    }

    [Fact]
    public async Task RunCoreAsync_ThrowingMapCaptureDoesNotCrashSessionOrBlockNeutralization()
    {
        var gamepad = new RecordingVirtualGamepad();
        using var controlSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var telemetrySocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneSocket = new UdpClient();
        using var phoneTelemetryReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneMapReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient();
        using var cancellation = new CancellationTokenSource();

        var reports = new List<string>();
        var reportsLock = new object();
        List<string> ReportCopy()
        {
            lock (reportsLock)
            {
                return [.. reports];
            }
        }

        var controlPort = ((IPEndPoint)controlSocket.Client.LocalEndPoint!).Port;
        var phoneTelemetryEndpoint = (IPEndPoint)phoneTelemetryReceiver.Client.LocalEndPoint!;
        var phoneMapEndpoint = (IPEndPoint)phoneMapReceiver.Client.LocalEndPoint!;

        var runnerTask = DriveSessionRunner.RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            phoneTelemetryEndpoint,
            phoneMapEndpoint,
            sessionId: 42,
            cancellationToken: cancellation.Token,
            report: message =>
            {
                lock (reportsLock)
                {
                    reports.Add(message);
                }
            },
            captureMapPacket: (_, _) => throw new InvalidOperationException("capture boom"));

        try
        {
            var controlBytes = ControlFrameV1Codec.Encode(new ControlFrame(
                sequence: 10,
                sessionId: 42,
                timestampMs: 1,
                steering: 0.5,
                throttle: 0.75,
                brake: 0,
                buttons: 0));
            await sender.SendAsync(controlBytes, new IPEndPoint(IPAddress.Loopback, controlPort));

            await WaitUntilAsync(
                () => gamepad.Frames.Count == 1,
                TimeSpan.FromSeconds(3),
                "control frame was not forwarded before throwing capture");
            await WaitUntilAsync(
                () => gamepad.NeutralizeCount >= 1,
                TimeSpan.FromSeconds(3),
                "throwing map capture blocked neutralization");
            await WaitUntilAsync(
                () => ReportCopy().Any(m => m.Contains("Mini-map capture skipped", StringComparison.Ordinal)),
                TimeSpan.FromSeconds(3),
                "throwing map capture failure was not reported");

            Assert.False(runnerTask.IsCompleted);
        }
        finally
        {
            cancellation.Cancel();
        }

        await Assert.ThrowsAnyAsync<OperationCanceledException>(
            () => runnerTask.WaitAsync(TimeSpan.FromSeconds(3)));
    }

    [Fact]
    public async Task RunCoreAsync_AllowsRePairingAndSequenceResetAfterSilence()
    {
        var gamepad = new RecordingVirtualGamepad();
        using var controlSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var telemetrySocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneSocket = new UdpClient();
        using var phoneTelemetryReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneMapReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient();
        using var cancellation = new CancellationTokenSource();

        var controlPort = ((IPEndPoint)controlSocket.Client.LocalEndPoint!).Port;
        var phoneTelemetryEndpoint = (IPEndPoint)phoneTelemetryReceiver.Client.LocalEndPoint!;
        var phoneMapEndpoint = (IPEndPoint)phoneMapReceiver.Client.LocalEndPoint!;

        var runnerTask = DriveSessionRunner.RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            phoneTelemetryEndpoint,
            phoneMapEndpoint,
            sessionId: 42,
            cancellation.Token);

        try
        {
            await sender.SendAsync(
                ControlFrameV1Codec.Encode(new ControlFrame(
                    sequence: 500,
                    sessionId: 42,
                    timestampMs: 5000,
                    steering: 0.4,
                    throttle: 0.2,
                    brake: 0,
                    buttons: 0)),
                new IPEndPoint(IPAddress.Loopback, controlPort));

            await WaitUntilAsync(
                () => gamepad.Frames.Count == 1,
                TimeSpan.FromSeconds(3),
                "initial control frame was not forwarded");

            // While stream is active (< 2s silence), a lower sequence stays rejected.
            await sender.SendAsync(
                ControlFrameV1Codec.Encode(new ControlFrame(
                    sequence: 1,
                    sessionId: 42,
                    timestampMs: 10,
                    steering: -0.9,
                    throttle: 0,
                    brake: 0,
                    buttons: 0)),
                new IPEndPoint(IPAddress.Loopback, controlPort));
            await Task.Delay(150);
            Assert.Single(gamepad.Frames);

            // Wait past the 2s silence threshold (simulating phone app restart / IP re-sync).
            await Task.Delay(TimeSpan.FromMilliseconds(2100));

            await sender.SendAsync(
                ControlFrameV1Codec.Encode(new ControlFrame(
                    sequence: 1,
                    sessionId: 42,
                    timestampMs: 16,
                    steering: -0.6,
                    throttle: 0.8,
                    brake: 0,
                    buttons: (uint)ControlButtons.B)),
                new IPEndPoint(IPAddress.Loopback, controlPort));

            await WaitUntilAsync(
                () => gamepad.Frames.Count == 2,
                TimeSpan.FromSeconds(3),
                "restarted phone stream was not accepted after silence");

            Assert.Equal(-0.6, gamepad.Frames[1].Steering, 3);
            Assert.Equal((uint)ControlButtons.B, gamepad.Frames[1].Buttons);
        }
        finally
        {
            cancellation.Cancel();
        }

        await Assert.ThrowsAnyAsync<OperationCanceledException>(
            () => runnerTask.WaitAsync(TimeSpan.FromSeconds(3)));
    }

    [Fact]
    public async Task RunCoreAsync_RecordsRejectedTelemetryDiagnosticAndDualModeLoopback()
    {
        var gamepad = new RecordingVirtualGamepad();
        using var controlSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var telemetrySocket = DriveSessionRunner.CreateTelemetrySocket(0);
        using var phoneSocket = new UdpClient();
        using var phoneTelemetryReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneMapReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender4 = new UdpClient();
        using var cancellation = new CancellationTokenSource();

        var telemetryPort = ((IPEndPoint)telemetrySocket.Client.LocalEndPoint!).Port;
        var phoneTelemetryEndpoint = (IPEndPoint)phoneTelemetryReceiver.Client.LocalEndPoint!;
        var phoneMapEndpoint = (IPEndPoint)phoneMapReceiver.Client.LocalEndPoint!;

        var snapshots = new List<DriveSessionSnapshot>();
        var snapshotsLock = new object();
        var reports = new List<string>();
        var reportsLock = new object();

        var runnerTask = DriveSessionRunner.RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            phoneTelemetryEndpoint,
            phoneMapEndpoint,
            sessionId: 42,
            cancellation.Token,
            report: msg => { lock (reportsLock) reports.Add(msg); },
            onStatus: snap => { lock (snapshotsLock) snapshots.Add(snap); });

        try
        {
            // Send truncated 232-byte (Sled-only) packet -> rejected with diagnostic
            await sender4.SendAsync(new byte[232], new IPEndPoint(IPAddress.Loopback, telemetryPort));

            await WaitUntilAsync(
                () =>
                {
                    lock (snapshotsLock)
                    {
                        return snapshots.Any(s =>
                            s.TelemetryPacketsRejected >= 1 &&
                            s.TelemetryDiagnostic is not null &&
                            s.TelemetryDiagnostic.Contains("232B rejected", StringComparison.Ordinal));
                    }
                },
                TimeSpan.FromSeconds(3),
                "rejected packet diagnostic snapshot was not published");

            // Now send valid 324-byte packet via IPv6 loopback if DualMode bound
            var fh6Bytes = Fh6PacketFactory.CreateValidPacket();
            if (telemetrySocket.Client.AddressFamily == AddressFamily.InterNetworkV6)
            {
                using var sender6 = new UdpClient(AddressFamily.InterNetworkV6);
                await sender6.SendAsync(fh6Bytes, new IPEndPoint(IPAddress.IPv6Loopback, telemetryPort));
            }
            else
            {
                await sender4.SendAsync(fh6Bytes, new IPEndPoint(IPAddress.Loopback, telemetryPort));
            }

            await WaitUntilAsync(
                () =>
                {
                    lock (snapshotsLock)
                    {
                        return snapshots.Any(s =>
                            s.TelemetryPacketsReceived >= 1 &&
                            s.TelemetryState == Fh6TelemetryFreshness.Live &&
                            s.TelemetryPacketsPerSecond > 0 &&
                            s.TelemetryDiagnostic is null);
                    }
                },
                TimeSpan.FromSeconds(3),
                "dual-stack telemetry packet was not accepted");

            lock (reportsLock)
            {
                Assert.Contains(reports, r => r.Contains("232 B", StringComparison.Ordinal));
            }
        }
        finally
        {
            cancellation.Cancel();
        }

        await Assert.ThrowsAnyAsync<OperationCanceledException>(
            () => runnerTask.WaitAsync(TimeSpan.FromSeconds(3)));
    }

    [Fact]
    public async Task RunCoreAsync_FiresLeftThumbPressedOnRisingEdgeOnlyAndTracksRate()
    {
        var gamepad = new RecordingVirtualGamepad();
        using var controlSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var telemetrySocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneSocket = new UdpClient();
        using var phoneTelemetryReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneMapReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient();
        using var cancellation = new CancellationTokenSource();

        var controlPort = ((IPEndPoint)controlSocket.Client.LocalEndPoint!).Port;
        var phoneTelemetryEndpoint = (IPEndPoint)phoneTelemetryReceiver.Client.LocalEndPoint!;
        var phoneMapEndpoint = (IPEndPoint)phoneMapReceiver.Client.LocalEndPoint!;

        var leftThumbEdges = 0;
        var snapshots = new List<DriveSessionSnapshot>();
        var snapshotsLock = new object();

        var runnerTask = DriveSessionRunner.RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            phoneTelemetryEndpoint,
            phoneMapEndpoint,
            sessionId: 42,
            cancellation.Token,
            onStatus: s => { lock (snapshotsLock) snapshots.Add(s); },
            onLeftThumbPressed: () => Interlocked.Increment(ref leftThumbEdges));

        try
        {
            // Hold LeftThumb across 2 packets -> only 1 rising edge
            await sender.SendAsync(
                ControlFrameV1Codec.Encode(new ControlFrame(1, 42, 10, 0, 0, 0, (uint)ControlButtons.LeftThumb)),
                new IPEndPoint(IPAddress.Loopback, controlPort));
            await sender.SendAsync(
                ControlFrameV1Codec.Encode(new ControlFrame(2, 42, 20, 0, 0, 0, (uint)ControlButtons.LeftThumb)),
                new IPEndPoint(IPAddress.Loopback, controlPort));
            // Release, then press again -> 2nd rising edge
            await sender.SendAsync(
                ControlFrameV1Codec.Encode(new ControlFrame(3, 42, 30, 0, 0, 0, 0)),
                new IPEndPoint(IPAddress.Loopback, controlPort));
            await sender.SendAsync(
                ControlFrameV1Codec.Encode(new ControlFrame(4, 42, 40, 0, 0, 0, (uint)ControlButtons.LeftThumb)),
                new IPEndPoint(IPAddress.Loopback, controlPort));

            await WaitUntilAsync(
                () => Volatile.Read(ref leftThumbEdges) == 2 &&
                      gamepad.Frames.Count >= 4 &&
                      SnapshotRatePositive(),
                TimeSpan.FromSeconds(3),
                "LeftThumb rising edges and control rate were not recorded");

            Assert.Equal(2, Volatile.Read(ref leftThumbEdges));

            bool SnapshotRatePositive()
            {
                lock (snapshotsLock)
                {
                    return snapshots.Any(s => s.ControlPacketsPerSecond > 0);
                }
            }
        }
        finally
        {
            cancellation.Cancel();
        }

        await Assert.ThrowsAnyAsync<OperationCanceledException>(
            () => runnerTask.WaitAsync(TimeSpan.FromSeconds(3)));
    }

    [Fact]
    public async Task RunCoreAsync_BroadcastsDetectedGameAndKeepsControlAliveAcrossSwitch()
    {
        var gamepad = new RecordingVirtualGamepad();
        using var controlSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var telemetrySocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneSocket = new UdpClient();
        using var phoneTelemetryReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var phoneMapReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var gameStateReceiver = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient();
        using var cancellation = new CancellationTokenSource();

        var controlPort = ((IPEndPoint)controlSocket.Client.LocalEndPoint!).Port;
        var snapshots = new List<DriveSessionSnapshot>();
        var snapshotsLock = new object();
        var gameLock = new object();
        DetectedGame? activeGame = DetectedGames.Fh6;
        DetectedGame? Detect()
        {
            lock (gameLock)
            {
                return activeGame;
            }
        }

        var runnerTask = DriveSessionRunner.RunCoreAsync(
            gamepad,
            controlSocket,
            telemetrySocket,
            phoneSocket,
            (IPEndPoint)phoneTelemetryReceiver.Client.LocalEndPoint!,
            (IPEndPoint)phoneMapReceiver.Client.LocalEndPoint!,
            sessionId: 42,
            cancellation.Token,
            onStatus: snapshot =>
            {
                lock (snapshotsLock)
                {
                    snapshots.Add(snapshot);
                }
            },
            phoneGameStateEndpoint: (IPEndPoint)gameStateReceiver.Client.LocalEndPoint!,
            detectGame: Detect);

        bool HasSnapshot(string id) =>
            SnapshotCopy().Any(s => s.ActiveGameId == id && s.ActiveGameName is not null);

        List<DriveSessionSnapshot> SnapshotCopy()
        {
            lock (snapshotsLock)
            {
                return [.. snapshots];
            }
        }

        try
        {
            using (var initial = await ReceiveGameStateAsync(
                       gameStateReceiver,
                       TimeSpan.FromSeconds(4),
                       requiredGame: DetectedGames.Fh6Id))
            {
                Assert.Equal(42u, initial.RootElement.GetProperty("session").GetUInt32());
                Assert.Equal("Forza Horizon 6", initial.RootElement.GetProperty("name").GetString());
            }

            await WaitUntilAsync(
                () => HasSnapshot(DetectedGames.Fh6Id),
                TimeSpan.FromSeconds(3),
                "initial detected game reached status snapshots");

            await sender.SendAsync(
                ControlFrameV1Codec.Encode(new ControlFrame(1, 42, 10, 0.25, 0.5, 0, 0)),
                new IPEndPoint(IPAddress.Loopback, controlPort));
            await WaitUntilAsync(
                () => gamepad.Frames.Count == 1,
                TimeSpan.FromSeconds(3),
                "control frame before game switch was not forwarded");

            lock (gameLock)
            {
                activeGame = DetectedGames.Sekiro;
            }

            using (var switched = await ReceiveGameStateAsync(
                       gameStateReceiver,
                       TimeSpan.FromSeconds(5),
                       requiredGame: DetectedGames.SekiroId))
            {
                Assert.Equal("Sekiro: Shadows Die Twice", switched.RootElement.GetProperty("name").GetString());
            }

            await WaitUntilAsync(
                () => HasSnapshot(DetectedGames.SekiroId),
                TimeSpan.FromSeconds(3),
                "switched game reached status snapshots");

            await sender.SendAsync(
                ControlFrameV1Codec.Encode(new ControlFrame(2, 42, 20, -0.4, 0, 0, 0)),
                new IPEndPoint(IPAddress.Loopback, controlPort));
            await WaitUntilAsync(
                () => gamepad.Frames.Count == 2,
                TimeSpan.FromSeconds(3),
                "control frame after game switch was not forwarded");
            Assert.Equal(-0.4, gamepad.Frames[1].Steering, 3);
        }
        finally
        {
            cancellation.Cancel();
        }

        await Assert.ThrowsAnyAsync<OperationCanceledException>(
            () => runnerTask.WaitAsync(TimeSpan.FromSeconds(3)));
    }

    private static IPAddress? FindNonLoopbackLocalAddress() =>
        NetworkInterface.GetAllNetworkInterfaces()
            .Where(adapter => adapter.OperationalStatus == OperationalStatus.Up)
            .SelectMany(adapter => adapter.GetIPProperties().UnicastAddresses)
            .Select(unicast => unicast.Address)
            .FirstOrDefault(address =>
                address.AddressFamily == AddressFamily.InterNetwork &&
                !IPAddress.IsLoopback(address) &&
                !address.ToString().StartsWith("169.254.", StringComparison.Ordinal));

    private static async Task WaitUntilAsync(
        Func<bool> condition,
        TimeSpan timeout,
        string description)
    {
        var deadline = DateTime.UtcNow + timeout;
        while (DateTime.UtcNow < deadline)
        {
            if (condition())
            {
                return;
            }

            await Task.Delay(20);
        }

        throw new TimeoutException($"Timed out waiting for: {description}.");
    }

    private static async Task<JsonDocument> ReceiveGameStateAsync(
        UdpClient receiver,
        TimeSpan timeout,
        string? requiredGame = null)
    {
        using var receiveCts = new CancellationTokenSource(timeout);
        while (true)
        {
            var datagram = await receiver.ReceiveAsync(receiveCts.Token);
            var doc = JsonDocument.Parse(datagram.Buffer);
            if (doc.RootElement.TryGetProperty("type", out var typeElement) &&
                typeElement.GetString() == "game_state" &&
                (requiredGame is null ||
                 (doc.RootElement.TryGetProperty("game", out var gameElement) &&
                  gameElement.GetString() == requiredGame)))
            {
                return doc;
            }

            doc.Dispose();
        }
    }

    private static async Task<JsonDocument> ReceiveLiveTelemetryAsync(UdpClient receiver, TimeSpan timeout)
    {
        var deadline = DateTime.UtcNow + timeout;
        while (DateTime.UtcNow < deadline)
        {
            var remaining = deadline - DateTime.UtcNow;
            var result = await receiver.ReceiveAsync().WaitAsync(remaining);
            var doc = JsonDocument.Parse(Encoding.UTF8.GetString(result.Buffer));
            if (doc.RootElement.GetProperty("status").GetString() == "live")
            {
                return doc;
            }
            doc.Dispose();
        }

        throw new TimeoutException("Did not receive live telemetry JSON within timeout.");
    }

    private sealed class RecordingVirtualGamepad : IVirtualGamepad
    {
        private readonly object sync = new();
        private readonly List<ControlFrame> frames = [];
        private int neutralizeCount;

        public List<ControlFrame> Frames
        {
            get
            {
                lock (sync)
                {
                    return [.. frames];
                }
            }
        }

        public int NeutralizeCount
        {
            get
            {
                lock (sync)
                {
                    return neutralizeCount;
                }
            }
        }

        public bool IsReady => true;

        public event Action<byte, byte>? FeedbackReceived;

        public void RaiseFeedback(byte largeMotor, byte smallMotor) =>
            FeedbackReceived?.Invoke(largeMotor, smallMotor);

        public void Submit(ControlFrame frame)
        {
            lock (sync)
            {
                frames.Add(frame);
            }
        }

        public void Neutralize()
        {
            lock (sync)
            {
                neutralizeCount++;
            }
        }

        public void Dispose()
        {
        }
    }
}
