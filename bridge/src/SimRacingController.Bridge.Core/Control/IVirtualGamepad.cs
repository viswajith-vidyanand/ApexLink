namespace SimRacingController.Bridge.Core.Control;

/// <summary>
/// Vendor-neutral destination for validated controller frames.
/// </summary>
public interface IVirtualGamepad : IDisposable
{
    bool IsReady { get; }

    void Submit(ControlFrame frame);

    void Neutralize();
}
