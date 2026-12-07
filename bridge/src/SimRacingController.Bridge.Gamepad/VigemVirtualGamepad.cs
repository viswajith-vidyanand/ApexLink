using SimRacingController.Bridge.Core.Control;

namespace SimRacingController.Bridge.Gamepad;

/// <summary>
/// Maps validated control frames to a virtual Xbox 360 controller.
/// </summary>
public sealed class VigemVirtualGamepad : IVirtualGamepad
{
    private static readonly (ControlButtons Mask, Xbox360GamepadButton Button)[] ButtonMap =
    [
        (ControlButtons.DpadUp, Xbox360GamepadButton.DpadUp),
        (ControlButtons.DpadDown, Xbox360GamepadButton.DpadDown),
        (ControlButtons.DpadLeft, Xbox360GamepadButton.DpadLeft),
        (ControlButtons.DpadRight, Xbox360GamepadButton.DpadRight),
        (ControlButtons.Start, Xbox360GamepadButton.Start),
        (ControlButtons.Back, Xbox360GamepadButton.Back),
        (ControlButtons.LeftThumb, Xbox360GamepadButton.LeftThumb),
        (ControlButtons.RightThumb, Xbox360GamepadButton.RightThumb),
        (ControlButtons.LeftShoulder, Xbox360GamepadButton.LeftShoulder),
        (ControlButtons.RightShoulder, Xbox360GamepadButton.RightShoulder),
        (ControlButtons.Guide, Xbox360GamepadButton.Guide),
        (ControlButtons.A, Xbox360GamepadButton.A),
        (ControlButtons.B, Xbox360GamepadButton.B),
        (ControlButtons.X, Xbox360GamepadButton.X),
        (ControlButtons.Y, Xbox360GamepadButton.Y),
    ];

    private readonly IXbox360GamepadDevice device;
    private readonly Action<byte, byte> feedbackForwarder;
    private bool disposed;

    public VigemVirtualGamepad()
        : this(new VigemXbox360GamepadDevice())
    {
    }

    internal VigemVirtualGamepad(IXbox360GamepadDevice device)
    {
        ArgumentNullException.ThrowIfNull(device);
        this.device = device;
        feedbackForwarder = (large, small) => FeedbackReceived?.Invoke(large, small);
        device.FeedbackReceived += feedbackForwarder;
        var connected = false;

        try
        {
            device.AutoSubmitReport = false;
            device.ResetReport();
            device.Connect();
            connected = true;
            Apply(0, 0, 0, 0);
            IsReady = true;
        }
        catch
        {
            if (connected)
            {
                device.Disconnect();
            }

            device.Dispose();
            throw;
        }
    }

    public bool IsReady { get; private set; }

    public event Action<byte, byte>? FeedbackReceived;

    public void Submit(ControlFrame frame)
    {
        ArgumentNullException.ThrowIfNull(frame);
        ThrowIfDisposed();
        Apply(frame.Steering, frame.Throttle, frame.Brake, frame.Buttons);
    }

    public void Neutralize()
    {
        ThrowIfDisposed();
        device.ResetReport();
        Apply(0, 0, 0, 0);
    }

    public void Dispose()
    {
        if (disposed)
        {
            return;
        }

        device.FeedbackReceived -= feedbackForwarder;

        try
        {
            device.ResetReport();
            Apply(0, 0, 0, 0);
        }
        finally
        {
            try
            {
                device.Disconnect();
            }
            finally
            {
                device.Dispose();
                disposed = true;
                IsReady = false;
            }
        }
    }

    private void Apply(double steering, double throttle, double brake, uint buttons)
    {
        device.SetSteering(ScaleSteering(steering));
        device.SetTriggers(ScaleTrigger(brake), ScaleTrigger(throttle));

        foreach (var (mask, button) in ButtonMap)
        {
            device.SetButtonState(button, (buttons & (uint)mask) != 0);
        }

        device.SubmitReport();
    }

    private static short ScaleSteering(double value) =>
        (short)Math.Round(value * 32767, MidpointRounding.AwayFromZero);

    private static byte ScaleTrigger(double value) =>
        (byte)Math.Round(value * 255, MidpointRounding.AwayFromZero);

    private void ThrowIfDisposed() => ObjectDisposedException.ThrowIf(disposed, this);
}
