using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;

namespace SimRacingController.Bridge.Gamepad;

/// <summary>
/// Answers phone LAN-discovery probes ("APEXLINK_DISCOVER_V1") so the
/// pairing screen's LAN Scan tab can find this bridge without typing IPs.
/// </summary>
public static class DiscoveryResponder
{
    public const int DiscoveryPort = 20131;
    public const string ProbePayload = "APEXLINK_DISCOVER_V1";

    public static async Task RunAsync(
        UdpClient socket,
        uint sessionId,
        string bridgeName,
        CancellationToken cancellationToken,
        Func<string?>? activeGameIdProvider = null)
    {
        ArgumentNullException.ThrowIfNull(socket);
        while (!cancellationToken.IsCancellationRequested)
        {
            UdpReceiveResult result;
            try
            {
                result = await socket.ReceiveAsync(cancellationToken).ConfigureAwait(false);
            }
            catch (OperationCanceledException)
            {
                return;
            }
            catch (SocketException)
            {
                if (cancellationToken.IsCancellationRequested)
                {
                    return;
                }

                continue;
            }

            var text = Encoding.UTF8.GetString(result.Buffer);
            if (!text.StartsWith(ProbePayload, StringComparison.Ordinal))
            {
                continue;
            }

            string? activeGameId;
            try
            {
                activeGameId = activeGameIdProvider?.Invoke();
            }
            catch
            {
                activeGameId = null;
            }

            var payload = JsonSerializer.Serialize(new
            {
                app = "ApexLink",
                v = 1,
                name = bridgeName,
                session = sessionId,
                game = activeGameId,
            });
            try
            {
                await socket.SendAsync(
                    Encoding.UTF8.GetBytes(payload),
                    result.RemoteEndPoint,
                    cancellationToken).ConfigureAwait(false);
            }
            catch (OperationCanceledException)
            {
                return;
            }
            catch (SocketException)
            {
                // A failed reply must never stop the bridge session.
            }
        }
    }
}
