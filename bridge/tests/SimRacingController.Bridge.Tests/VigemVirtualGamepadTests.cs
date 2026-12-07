using SimRacingController.Bridge.Core.Control;
using SimRacingController.Bridge.Gamepad;

namespace SimRacingController.Bridge.Tests;

public sealed class VigemVirtualGamepadTests
{
    [Fact]
    public void Constructor_ConnectsAndPublishesNeutralReport()
    {
        var device = new FakeXbox360GamepadDevice();
        using var gamepad = new VigemVirtualGamepad(device);

        Assert.True(gamepad.IsReady);
        Assert.False(device.AutoSubmitReport);
        Assert.Equal(1, device.ConnectCount);
        Assert.Equal(1, device.ResetReportCount);
        Assert.Equal(1, device.SubmitReportCount);
        AssertNeutral(device);
    }

    [Theory]
    [InlineData(-1, -32767)]
    [InlineData(-0.25, -8192)]
    [InlineData(0, 0)]
    [InlineData(0.25, 8192)]
    [InlineData(1, 32767)]
    public void Submit_MapsSteeringToLeftThumbX(double steering, int expected)
    {
        var device = new FakeXbox360GamepadDevice();
        using var gamepad = new VigemVirtualGamepad(device);

        gamepad.Submit(ControlFrameTests.CreateFrame(steering: steering, throttle: 0.5, brake: 0));

        Assert.Equal(expected, device.LeftThumbX);
        Assert.Equal(128, device.RightTrigger);
        Assert.Equal(0, device.LeftTrigger);
    }

    [Theory]
    [InlineData(0, 0, 0, 0)]
    [InlineData(0.2, 0.5, 51, 128)]
    [InlineData(1, 1, 255, 255)]
    public void Submit_MapsThrottleToRightTriggerAndBrakeToLeftTrigger(
        double throttle,
        double brake,
        int expectedRight,
        int expectedLeft)
    {
        var device = new FakeXbox360GamepadDevice();
        using var gamepad = new VigemVirtualGamepad(device);

        gamepad.Submit(ControlFrameTests.CreateFrame(throttle: throttle, brake: brake));

        Assert.Equal(expectedRight, device.RightTrigger);
        Assert.Equal(expectedLeft, device.LeftTrigger);
    }

    [Theory]
    [InlineData(0x0001, "DpadUp")]
    [InlineData(0x0002, "DpadDown")]
    [InlineData(0x0004, "DpadLeft")]
    [InlineData(0x0008, "DpadRight")]
    [InlineData(0x0010, "Start")]
    [InlineData(0x0020, "Back")]
    [InlineData(0x0040, "LeftThumb")]
    [InlineData(0x0080, "RightThumb")]
    [InlineData(0x0100, "LeftShoulder")]
    [InlineData(0x0200, "RightShoulder")]
    [InlineData(0x0400, "Guide")]
    [InlineData(0x1000, "A")]
    [InlineData(0x2000, "B")]
    [InlineData(0x4000, "X")]
    [InlineData(0x8000, "Y")]
    public void Submit_MapsEverySupportedButtonBitExplicitly(
        uint buttonMask,
        string expectedButtonName)
    {
        var expectedButton = Enum.Parse<Xbox360GamepadButton>(expectedButtonName);
        var device = new FakeXbox360GamepadDevice();
        using var gamepad = new VigemVirtualGamepad(device);

        gamepad.Submit(ControlFrameTests.CreateFrame(buttons: buttonMask));

        Assert.All(
            Enum.GetValues<Xbox360GamepadButton>(),
            button => Assert.Equal(button == expectedButton, device.IsPressed(button)));
    }

    [Fact]
    public void Submit_ReleasesButtonsAbsentFromTheNextFrameAndSubmitsOnce()
    {
        var device = new FakeXbox360GamepadDevice();
        using var gamepad = new VigemVirtualGamepad(device);
        gamepad.Submit(ControlFrameTests.CreateFrame(buttons: (uint)ControlButtons.A));
        var initialAndFirstSubmitCount = device.SubmitReportCount;

        gamepad.Submit(ControlFrameTests.CreateFrame(sequence: 2, buttons: (uint)ControlButtons.B));

        Assert.False(device.IsPressed(Xbox360GamepadButton.A));
        Assert.True(device.IsPressed(Xbox360GamepadButton.B));
        Assert.Equal(initialAndFirstSubmitCount + 1, device.SubmitReportCount);
    }

    [Fact]
    public void Neutralize_ResetsEveryControlAndSubmitsOneNeutralReport()
    {
        var device = new FakeXbox360GamepadDevice();
        using var gamepad = new VigemVirtualGamepad(device);
        gamepad.Submit(ControlFrameTests.CreateFrame(
            steering: -1,
            throttle: 1,
            brake: 1,
            buttons: ControlFrame.SupportedButtonMask));
        var submitCount = device.SubmitReportCount;

        gamepad.Neutralize();

        Assert.True(gamepad.IsReady);
        Assert.Equal(submitCount + 1, device.SubmitReportCount);
        AssertNeutral(device);
    }

    [Fact]
    public void Dispose_NeutralizesBeforeDisconnectAndIsIdempotent()
    {
        var device = new FakeXbox360GamepadDevice();
        var gamepad = new VigemVirtualGamepad(device);
        gamepad.Submit(ControlFrameTests.CreateFrame(throttle: 1));
        var submitCount = device.SubmitReportCount;
        device.Events.Clear();

        gamepad.Dispose();
        gamepad.Dispose();

        Assert.False(gamepad.IsReady);
        Assert.Equal(1, device.DisconnectCount);
        Assert.Equal(1, device.DisposeCount);
        Assert.Equal(submitCount + 1, device.SubmitReportCount);
        Assert.Equal(["submit", "disconnect", "dispose"], device.Events);
        AssertNeutral(device);
    }

    [Fact]
    public void SubmitOrNeutralize_AfterDispose_Throws()
    {
        var gamepad = new VigemVirtualGamepad(new FakeXbox360GamepadDevice());
        gamepad.Dispose();

        Assert.Throws<ObjectDisposedException>(
            () => gamepad.Submit(ControlFrameTests.CreateFrame()));
        Assert.Throws<ObjectDisposedException>(gamepad.Neutralize);
    }

    [Fact]
    public void Submit_NullFrame_Throws()
    {
        using var gamepad = new VigemVirtualGamepad(new FakeXbox360GamepadDevice());

        Assert.Throws<ArgumentNullException>(() => gamepad.Submit(null!));
    }

    [Fact]
    public void Constructor_NullDevice_Throws()
    {
        Assert.Throws<ArgumentNullException>(() => new VigemVirtualGamepad(null!));
    }

    [Fact]
    public void Constructor_ConnectFailureDisposesDevice()
    {
        var device = new FakeXbox360GamepadDevice { ThrowOnConnect = true };

        Assert.Throws<InvalidOperationException>(() => new VigemVirtualGamepad(device));
        Assert.Equal(1, device.DisposeCount);
    }

    private static void AssertNeutral(FakeXbox360GamepadDevice device)
    {
        Assert.Equal(0, device.LeftThumbX);
        Assert.Equal(0, device.RightTrigger);
        Assert.Equal(0, device.LeftTrigger);
        Assert.All(
            Enum.GetValues<Xbox360GamepadButton>(),
            button => Assert.False(device.IsPressed(button)));
    }

    [Fact]
    public void FeedbackReceived_ForwardsDeviceMotorBytes()
    {
        var device = new FakeXbox360GamepadDevice();
        using var pad = new VigemVirtualGamepad(device);
        byte? large = null;
        byte? small = null;
        pad.FeedbackReceived += (l, s) =>
        {
            large = l;
            small = s;
        };

        device.RaiseFeedback(200, 40);

        Assert.Equal((byte?)200, large);
        Assert.Equal((byte?)40, small);
    }

    private sealed class FakeXbox360GamepadDevice : IXbox360GamepadDevice
    {
        private readonly Dictionary<Xbox360GamepadButton, bool> buttons = [];

        public event Action<byte, byte>? FeedbackReceived;

        public void RaiseFeedback(byte largeMotor, byte smallMotor) =>
            FeedbackReceived?.Invoke(largeMotor, smallMotor);

        public bool AutoSubmitReport { get; set; } = true;
        public bool ThrowOnConnect { get; init; }
        public int ConnectCount { get; private set; }
        public int DisconnectCount { get; private set; }
        public int DisposeCount { get; private set; }
        public int ResetReportCount { get; private set; }
        public int SubmitReportCount { get; private set; }
        public short LeftThumbX { get; private set; }
        public byte RightTrigger { get; private set; }
        public byte LeftTrigger { get; private set; }
        public List<string> Events { get; } = [];

        public void Connect()
        {
            if (ThrowOnConnect)
            {
                throw new InvalidOperationException("Synthetic connect failure.");
            }

            ConnectCount++;
            Events.Add("connect");
        }

        public void Disconnect()
        {
            DisconnectCount++;
            Events.Add("disconnect");
        }

        public void ResetReport()
        {
            ResetReportCount++;
            LeftThumbX = 0;
            RightTrigger = 0;
            LeftTrigger = 0;
            buttons.Clear();
        }

        public void SetSteering(short value) => LeftThumbX = value;

        public void SetTriggers(byte left, byte right)
        {
            LeftTrigger = left;
            RightTrigger = right;
        }

        public void SetButtonState(Xbox360GamepadButton button, bool pressed) => buttons[button] = pressed;

        public void SubmitReport()
        {
            SubmitReportCount++;
            Events.Add("submit");
        }

        public bool IsPressed(Xbox360GamepadButton button) => buttons.TryGetValue(button, out var pressed) && pressed;

        public void Dispose()
        {
            DisposeCount++;
            Events.Add("dispose");
        }
    }
}
