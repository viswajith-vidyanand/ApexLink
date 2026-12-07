using System.Net;
using SimRacingController.Bridge.Gamepad;

namespace SimRacingController.Bridge.Cli;

public static class DriveCommand
{
    public static Task RunAsync(
        IPAddress phoneIp,
        uint sessionId,
        CancellationToken cancellationToken) =>
        DriveSessionRunner.RunAsync(
            phoneIp,
            sessionId,
            cancellationToken,
            Console.WriteLine);
}
