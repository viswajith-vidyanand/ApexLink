using System;

namespace SimRacingController.Bridge.Core.Control;

/// <summary>
/// Vendor-neutral destination for validated controller frames.
/// </summary>
public interface IVirtualGamepad : IDisposable
{
    bool IsReady { get; }

    /// <summary>
    /// Raised when the game changes rumble motors for this pad. Values are
    /// raw motor bytes 0–255 (large motor, small motor). May fire on a
    /// vendor callback thread.
    /// </summary>
    event Action<byte, byte>? FeedbackReceived;

    void Submit(ControlFrame frame);

    void Neutralize();
}
