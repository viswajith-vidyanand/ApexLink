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
        }
        finally
        {
            cancellation.Cancel();
        }

        // The responder exits cleanly on cancellation.
        await responderTask.WaitAsync(TimeSpan.FromSeconds(3));
    }
}
