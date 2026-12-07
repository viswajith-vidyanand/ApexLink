using SimRacingController.Bridge.Core.Control;
using SimRacingController.Bridge.Gamepad;

namespace SimRacingController.Bridge.Tests;

public sealed class GamepadSmokeRunnerTests
{
    [Fact]
    public async Task RunAsync_PublicOverloadWithCancelledTokenStillNeutralizes()
    {
        var gamepad = new FakeVirtualGamepad();
        using var cancellation = new CancellationTokenSource();
        cancellation.Cancel();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            GamepadSmokeRunner.RunAsync(gamepad, cancellation.Token));

        Assert.Single(gamepad.Frames);
        Assert.Equal(1, gamepad.NeutralizeCount);
    }

    [Fact]
    public async Task RunAsync_ExecutesBoundedCenterGentleInputNeutralSequence()
    {
        var gamepad = new FakeVirtualGamepad();
        var delays = new List<TimeSpan>();

        await GamepadSmokeRunner.RunAsync(
            gamepad,
            (delay, _) =>
            {
                delays.Add(delay);
                return Task.CompletedTask;
            },
            CancellationToken.None);

        Assert.Equal(2, gamepad.Frames.Count);
        Assert.Equal(1u, gamepad.Frames[0].Sequence);
        Assert.Equal(0, gamepad.Frames[0].Steering);
        Assert.Equal(0, gamepad.Frames[0].Throttle);
        Assert.Equal(0, gamepad.Frames[0].Brake);
        Assert.Equal(2u, gamepad.Frames[1].Sequence);
        Assert.Equal(0.25, gamepad.Frames[1].Steering);
        Assert.Equal(0.2, gamepad.Frames[1].Throttle);
        Assert.Equal(0, gamepad.Frames[1].Brake);
        Assert.Equal(0u, gamepad.Frames[1].Buttons);
        Assert.Equal(
            [TimeSpan.FromMilliseconds(750), TimeSpan.FromMilliseconds(750)],
            delays);
        Assert.Equal(1, gamepad.NeutralizeCount);
        Assert.Equal(0, gamepad.DisposeCount);
    }

    [Fact]
    public async Task RunAsync_InterruptedSequenceStillNeutralizes()
    {
        var gamepad = new FakeVirtualGamepad();

        await Assert.ThrowsAsync<OperationCanceledException>(() =>
            GamepadSmokeRunner.RunAsync(
                gamepad,
                (_, _) => Task.FromException(new OperationCanceledException()),
                CancellationToken.None));

        Assert.Single(gamepad.Frames);
        Assert.Equal(1, gamepad.NeutralizeCount);
    }

    [Fact]
    public async Task RunAsync_NullGamepad_Throws()
    {
        await Assert.ThrowsAsync<ArgumentNullException>(() =>
            GamepadSmokeRunner.RunAsync(
                null!,
                (_, _) => Task.CompletedTask,
                CancellationToken.None));
    }

    private sealed class FakeVirtualGamepad : IVirtualGamepad
    {
        public List<ControlFrame> Frames { get; } = [];
        public int NeutralizeCount { get; private set; }
        public int DisposeCount { get; private set; }
        public bool IsReady => true;

        public event Action<byte, byte>? FeedbackReceived;

        public void RaiseFeedback(byte largeMotor, byte smallMotor) =>
            FeedbackReceived?.Invoke(largeMotor, smallMotor);

        public void Submit(ControlFrame frame) => Frames.Add(frame);

        public void Neutralize() => NeutralizeCount++;

        public void Dispose() => DisposeCount++;
    }
}
