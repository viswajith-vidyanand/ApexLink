using SimRacingController.Bridge.Core.Control;

namespace SimRacingController.Bridge.Core.Drive;

/// <summary>
/// Filters one manual session and evaluates its fail-safe state without owning sockets.
/// </summary>
public sealed class DriveInputProcessor
{
    private readonly uint sessionId;
    private readonly ControlFrameFailSafeEvaluator failSafe;

    public DriveInputProcessor(uint sessionId, TimeSpan timeout)
    {
        if (sessionId == 0)
        {
            throw new ArgumentOutOfRangeException(nameof(sessionId), sessionId, "Session ID must be nonzero.");
        }

        this.sessionId = sessionId;
        failSafe = new ControlFrameFailSafeEvaluator(timeout);
    }

    public bool TryAccept(ControlFrame frame)
    {
        ArgumentNullException.ThrowIfNull(frame);
        return frame.SessionId == sessionId && failSafe.Accept(frame);
    }

    public ControlFrame Evaluate(TimeSpan age) => failSafe.Evaluate(age);
}
