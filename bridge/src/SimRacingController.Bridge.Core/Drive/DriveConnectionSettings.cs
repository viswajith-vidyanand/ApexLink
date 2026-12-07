using System.Net;
using System.Net.Sockets;

namespace SimRacingController.Bridge.Core.Drive;

public sealed record DriveConnectionSettings(IPAddress PhoneIp, uint SessionId)
{
    public static bool TryCreate(
        string? phoneIp,
        string? sessionId,
        out DriveConnectionSettings? settings,
        out string? error)
    {
        settings = null;
        error = null;

        if (!IPAddress.TryParse(phoneIp, out var address) || address.AddressFamily != AddressFamily.InterNetwork)
        {
            error = "Enter a valid phone IPv4 address.";
            return false;
        }

        if (!uint.TryParse(sessionId, out var session) || session == 0)
        {
            error = "Session ID must be a number from 1 through 4294967295.";
            return false;
        }

        settings = new DriveConnectionSettings(address, session);
        return true;
    }
}
