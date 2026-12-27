using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using SimRacingController.Bridge.Gamepad;
using Xunit;

namespace SimRacingController.Bridge.Tests;

public sealed class DiscoveryResponderTests
{
    [Fact]
    public async Task ResponderAnswersProbeWithBridgeIdentity()
    {
        using var responderSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var cancellation = new CancellationTokenSource();
        var responderPort = ((IPEndPoint)responderSocket.Client.LocalEndPoint!).Port;

        var responderTask = DiscoveryResponder.RunAsync(
            responderSocket,
            sessionId: 424242,
            bridgeName: "TEST-RIG",
            cancellation.Token);
        try
        {
            await sender.SendAsync(
                Encoding.UTF8.GetBytes(DiscoveryResponder.ProbePayload),
                new IPEndPoint(IPAddress.Loopback, responderPort));

            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(3));
            var reply = await sender.ReceiveAsync(timeout.Token);
            var payload = JsonSerializer.Deserialize<JsonElement>(
                Encoding.UTF8.GetString(reply.Buffer));

            Assert.Equal("ApexLink", payload.GetProperty("app").GetString());
            Assert.Equal("TEST-RIG", payload.GetProperty("name").GetString());
            Assert.Equal(424242u, payload.GetProperty("session").GetUInt32());
            Assert.Equal(JsonValueKind.Null, payload.GetProperty("game").ValueKind);
        }
        finally
        {
            cancellation.Cancel();
        }

        // The responder exits cleanly on cancellation.
        await responderTask.WaitAsync(TimeSpan.FromSeconds(3));
    }

    [Fact]
    public async Task ResponderIncludesActiveGameAndToleratesProviderFailure()
    {
        using var responderSocket = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var sender = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        using var cancellation = new CancellationTokenSource();
        var responderPort = ((IPEndPoint)responderSocket.Client.LocalEndPoint!).Port;

        string? activeGame = "fh6";
        var responderTask = DiscoveryResponder.RunAsync(
            responderSocket,
            sessionId: 7,
            bridgeName: "RIG",
            cancellation.Token,
            () => activeGame is null
                ? throw new InvalidOperationException("detector failed")
                : activeGame);
        try
        {
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(3));
            await sender.SendAsync(
                Encoding.UTF8.GetBytes(DiscoveryResponder.ProbePayload),
                new IPEndPoint(IPAddress.Loopback, responderPort));
            var first = await sender.ReceiveAsync(timeout.Token);
            using (var firstDoc = JsonDocument.Parse(Encoding.UTF8.GetString(first.Buffer)))
            {
                Assert.Equal("fh6", firstDoc.RootElement.GetProperty("game").GetString());
            }

            activeGame = "sekiro";
            await sender.SendAsync(
                Encoding.UTF8.GetBytes(DiscoveryResponder.ProbePayload),
                new IPEndPoint(IPAddress.Loopback, responderPort));
            var second = await sender.ReceiveAsync(timeout.Token);
            using (var secondDoc = JsonDocument.Parse(Encoding.UTF8.GetString(second.Buffer)))
            {
                Assert.Equal("sekiro", secondDoc.RootElement.GetProperty("game").GetString());
            }

            // A throwing provider degrades to a null game instead of silencing discovery.
            activeGame = null;
            await sender.SendAsync(
                Encoding.UTF8.GetBytes(DiscoveryResponder.ProbePayload),
                new IPEndPoint(IPAddress.Loopback, responderPort));
            var third = await sender.ReceiveAsync(timeout.Token);
            using (var thirdDoc = JsonDocument.Parse(Encoding.UTF8.GetString(third.Buffer)))
            {
                Assert.Equal("RIG", thirdDoc.RootElement.GetProperty("name").GetString());
                Assert.Equal(JsonValueKind.Null, thirdDoc.RootElement.GetProperty("game").ValueKind);
            }
        }
        finally
        {
            cancellation.Cancel();
        }

        await responderTask.WaitAsync(TimeSpan.FromSeconds(3));
    }
}
