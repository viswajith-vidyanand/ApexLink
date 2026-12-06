namespace SimRacingController.Bridge.Core.Control;

/// <summary>
/// One validated, immutable controller input frame.
/// </summary>
public sealed record ControlFrame
{
    public const uint SupportedButtonMask = 0xF7FF;

    public ControlFrame(
        uint sequence,
        uint sessionId,
        ulong timestampMs,
        double steering,
        double throttle,
        double brake,
        uint buttons)
    {
        ValidateRange(steering, -1, 1, nameof(steering));
        ValidateRange(throttle, 0, 1, nameof(throttle));
        ValidateRange(brake, 0, 1, nameof(brake));

        if ((buttons & ~SupportedButtonMask) != 0)
        {
            throw new ArgumentOutOfRangeException(
                nameof(buttons),
                buttons,
                $"Only standard Xbox 360 button bits 0x{SupportedButtonMask:X8} are supported.");
        }

        Sequence = sequence;
        SessionId = sessionId;
        TimestampMs = timestampMs;
        Steering = steering;
        Throttle = throttle;
        Brake = brake;
        Buttons = buttons;
    }

    public uint Sequence { get; }

    public uint SessionId { get; }

    public ulong TimestampMs { get; }

    public double Steering { get; }

    public double Throttle { get; }

    public double Brake { get; }

    public uint Buttons { get; }

    public ControlFrame NeutralControls() => new(
        Sequence,
        SessionId,
        TimestampMs,
        steering: 0,
        throttle: 0,
        brake: 0,
        buttons: 0);

    private static void ValidateRange(double value, double minimum, double maximum, string parameterName)
    {
        if (!double.IsFinite(value) || value < minimum || value > maximum)
        {
            throw new ArgumentOutOfRangeException(
                parameterName,
                value,
                $"Value must be finite and in the range {minimum} through {maximum}.");
        }
    }
}
