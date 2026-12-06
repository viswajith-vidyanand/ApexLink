using SimRacingController.Bridge.Core.Control;

namespace SimRacingController.Bridge.Gamepad;

/// <summary>
/// Runs a finite, gentle manual verification sequence and always finishes neutral.
/// </summary>
public static class GamepadSmokeRunner
{
    private static readonly TimeSpan StepDelay = TimeSpan.FromMilliseconds(750);

    public static Task RunAsync(IVirtualGamepad gamepad, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(gamepad);
        return RunAsync(gamepad, Task.Delay, cancellationToken);
    }

    internal static async Task RunAsync(
        IVirtualGamepad gamepad,
        Func<TimeSpan, CancellationToken, Task> delayAsync,
        CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(gamepad);
        ArgumentNullException.ThrowIfNull(delayAsync);

        try
        {
            gamepad.Submit(new ControlFrame(1, 1, 0, 0, 0, 0, 0));
            await delayAsync(StepDelay, cancellationToken);
            gamepad.Submit(new ControlFrame(2, 1, 750, 0.25, 0.2, 0, 0));
            await delayAsync(StepDelay, cancellationToken);
        }
        finally
        {
            gamepad.Neutralize();
        }
    }
}
