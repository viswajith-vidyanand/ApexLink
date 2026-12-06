namespace SimRacingController.Bridge.Core.Control;

/// <summary>
/// Applies latest-sequence-wins filtering and neutralizes controls when the latest frame is stale.
/// </summary>
public sealed class ControlFrameFailSafeEvaluator
{
    private static readonly ControlFrame EmptyNeutral = new(0, 0, 0, 0, 0, 0, 0);

    private readonly TimeSpan timeout;
    private ControlFrame? latest;

    public ControlFrameFailSafeEvaluator(TimeSpan timeout)
    {
        if (timeout < TimeSpan.Zero)
        {
            throw new ArgumentOutOfRangeException(nameof(timeout), timeout, "Timeout cannot be negative.");
        }

        this.timeout = timeout;
    }

    public bool Accept(ControlFrame frame)
    {
        ArgumentNullException.ThrowIfNull(frame);

        if (latest is not null && frame.Sequence <= latest.Sequence)
        {
            return false;
        }

        latest = frame;
        return true;
    }

    public ControlFrame Evaluate(TimeSpan age)
    {
        if (age < TimeSpan.Zero)
        {
            throw new ArgumentOutOfRangeException(nameof(age), age, "Frame age cannot be negative.");
        }

        if (latest is null)
        {
            return EmptyNeutral;
        }

        return age > timeout
            ? latest.NeutralControls()
            : latest;
    }
}
