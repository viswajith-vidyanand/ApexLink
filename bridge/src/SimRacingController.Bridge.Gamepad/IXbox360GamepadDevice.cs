namespace SimRacingController.Bridge.Gamepad;

internal enum Xbox360GamepadButton
{
    DpadUp,
    DpadDown,
    DpadLeft,
    DpadRight,
    Start,
    Back,
    LeftThumb,
    RightThumb,
    LeftShoulder,
    RightShoulder,
    Guide,
    A,
    B,
    X,
    Y,
}

internal interface IXbox360GamepadDevice : IDisposable
{
    /// <summary>Raised with raw game-requested motor bytes (large, small).</summary>
    event Action<byte, byte>? FeedbackReceived;

    bool AutoSubmitReport { get; set; }

    void Connect();

    void Disconnect();

    void ResetReport();

    void SetSteering(short value);

    void SetTriggers(byte left, byte right);

    void SetButtonState(Xbox360GamepadButton button, bool pressed);

    void SubmitReport();
}
