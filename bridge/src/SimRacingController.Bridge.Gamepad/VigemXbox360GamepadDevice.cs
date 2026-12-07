using System.Diagnostics.CodeAnalysis;
using Nefarius.ViGEm.Client;
using Nefarius.ViGEm.Client.Targets;
using Nefarius.ViGEm.Client.Targets.Xbox360;

namespace SimRacingController.Bridge.Gamepad;

/// <summary>
/// Thin real-hardware boundary. Exercised only by the manual gamepad-smoke command.
/// </summary>
[ExcludeFromCodeCoverage]
internal sealed class VigemXbox360GamepadDevice : IXbox360GamepadDevice
{
    private readonly ViGEmClient client;
    private readonly IXbox360Controller controller;
    private readonly Xbox360FeedbackReceivedEventHandler feedbackHandler;

    public VigemXbox360GamepadDevice()
    {
        client = new ViGEmClient();
        try
        {
            controller = client.CreateXbox360Controller();
            feedbackHandler = (_, e) =>
                FeedbackReceived?.Invoke(e.LargeMotor, e.SmallMotor);
            controller.FeedbackReceived += feedbackHandler;
        }
        catch
        {
            client.Dispose();
            throw;
        }
    }

    public event Action<byte, byte>? FeedbackReceived;

    public bool AutoSubmitReport
    {
        get => controller.AutoSubmitReport;
        set => controller.AutoSubmitReport = value;
    }

    public void Connect() => controller.Connect();

    public void Disconnect() => controller.Disconnect();

    public void ResetReport() => controller.ResetReport();

    public void SetSteering(short value) => controller.SetAxisValue(Xbox360Axis.LeftThumbX, value);

    public void SetTriggers(byte left, byte right)
    {
        controller.SetSliderValue(Xbox360Slider.LeftTrigger, left);
        controller.SetSliderValue(Xbox360Slider.RightTrigger, right);
    }

    public void SetButtonState(Xbox360GamepadButton button, bool pressed) =>
        controller.SetButtonState(MapButton(button), pressed);

    public void SubmitReport() => controller.SubmitReport();

    public void Dispose()
    {
        controller.FeedbackReceived -= feedbackHandler;
        try
        {
            (controller as IDisposable)?.Dispose();
        }
        finally
        {
            client.Dispose();
        }
    }

    private static Xbox360Button MapButton(Xbox360GamepadButton button) => button switch
    {
        Xbox360GamepadButton.DpadUp => Xbox360Button.Up,
        Xbox360GamepadButton.DpadDown => Xbox360Button.Down,
        Xbox360GamepadButton.DpadLeft => Xbox360Button.Left,
        Xbox360GamepadButton.DpadRight => Xbox360Button.Right,
        Xbox360GamepadButton.Start => Xbox360Button.Start,
        Xbox360GamepadButton.Back => Xbox360Button.Back,
        Xbox360GamepadButton.LeftThumb => Xbox360Button.LeftThumb,
        Xbox360GamepadButton.RightThumb => Xbox360Button.RightThumb,
        Xbox360GamepadButton.LeftShoulder => Xbox360Button.LeftShoulder,
        Xbox360GamepadButton.RightShoulder => Xbox360Button.RightShoulder,
        Xbox360GamepadButton.Guide => Xbox360Button.Guide,
        Xbox360GamepadButton.A => Xbox360Button.A,
        Xbox360GamepadButton.B => Xbox360Button.B,
        Xbox360GamepadButton.X => Xbox360Button.X,
        Xbox360GamepadButton.Y => Xbox360Button.Y,
        _ => throw new ArgumentOutOfRangeException(nameof(button), button, "Unknown Xbox 360 button."),
    };
}
