using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using SimRacingController.Bridge.Core.Control;
using SimRacingController.Bridge.Core.Drive;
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
        Assert.Equal("4", liveDoc.RootElement.GetProperty("gear").GetString());
        liveDoc.Dispose();

        Assert.True(MapCapturePacketV1.TryDecode(mapResult.Buffer, out var mapFrame, out _));
        Assert.Equal(42u, mapFrame!.SessionId);
        Assert.True(mapFrame.LightsOn);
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
        public List<ControlFrame> Frames { get; } = [];
        public int NeutralizeCount { get; private set; }
        public bool IsReady => true;

        public void Submit(ControlFrame frame) => Frames.Add(frame);

        public void Neutralize() => NeutralizeCount++;

        public void Dispose()
        {
        }
    }
}
