using SimRacingController.Bridge.Core.Control;
using SimRacingController.Bridge.Core.Drive;

namespace SimRacingController.Bridge.Tests;

public sealed class DriveInputProcessorTests
{
    [Fact]
    public void AcceptsOnlyMatchingSessionAndIncreasingSequences()
    {
        var processor = new DriveInputProcessor(7, TimeSpan.FromMilliseconds(250));

        Assert.False(processor.TryAccept(Frame(sequence: 100, session: 8)));
        Assert.True(processor.TryAccept(Frame(sequence: 10, session: 7)));
        Assert.False(processor.TryAccept(Frame(sequence: 9, session: 7)));
        Assert.False(processor.TryAccept(Frame(sequence: 10, session: 7)));
        Assert.False(processor.TryAccept(Frame(sequence: 99, session: 8)));
        Assert.True(processor.TryAccept(Frame(sequence: 11, session: 7)));
    }

    [Fact]
    public void WrongSessionDoesNotReplaceLastValidFrameAndTimeoutNeutralizes()
    {
        var processor = new DriveInputProcessor(7, TimeSpan.FromMilliseconds(250));
        Assert.True(processor.TryAccept(Frame(sequence: 10, session: 7, steering: 0.5)));
        Assert.False(processor.TryAccept(Frame(sequence: 99, session: 8, steering: -1)));

        var recent = processor.Evaluate(TimeSpan.FromMilliseconds(100));
        Assert.Equal(10u, recent.Sequence);
        Assert.Equal(0.5, recent.Steering);

        var stale = processor.Evaluate(TimeSpan.FromMilliseconds(251));
        Assert.Equal(10u, stale.Sequence);
        Assert.Equal(0, stale.Steering);
        Assert.Equal(0, stale.Throttle);
        Assert.Equal(0, stale.Brake);
        Assert.Equal(0u, stale.Buttons);
    }

    private static ControlFrame Frame(uint sequence, uint session, double steering = 0) =>
        new(sequence, session, 1, steering, 0.5, 0.25, 0);
}
