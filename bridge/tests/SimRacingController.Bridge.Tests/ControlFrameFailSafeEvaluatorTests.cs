using SimRacingController.Bridge.Core.Control;

namespace SimRacingController.Bridge.Tests;

public sealed class ControlFrameFailSafeEvaluatorTests
{
    private static readonly TimeSpan Timeout = TimeSpan.FromMilliseconds(500);

    [Fact]
    public void Evaluate_NoAcceptedFrame_ReturnsNeutral()
    {
        var evaluator = new ControlFrameFailSafeEvaluator(Timeout);

        var output = evaluator.Evaluate(TimeSpan.Zero);

        Assert.Equal(0u, output.Sequence);
        Assert.Equal(0, output.Steering);
        Assert.Equal(0, output.Throttle);
        Assert.Equal(0, output.Brake);
        Assert.Equal(0u, output.Buttons);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(250)]
    [InlineData(500)]
    public void Evaluate_NewestFrameWithinInclusiveTimeout_ReturnsItUnchanged(double ageMs)
    {
        var evaluator = new ControlFrameFailSafeEvaluator(Timeout);
        var latest = ControlFrameTests.CreateFrame(sequence: 10);
        Assert.True(evaluator.Accept(latest));

        var output = evaluator.Evaluate(TimeSpan.FromMilliseconds(ageMs));

        Assert.Same(latest, output);
    }

    [Fact]
    public void Evaluate_AfterTimeout_NeutralizesControlsAndPreservesFrameIdentity()
    {
        var evaluator = new ControlFrameFailSafeEvaluator(Timeout);
        var latest = ControlFrameTests.CreateFrame(
            sequence: 0xF1234567,
            sessionId: 0x89ABCDEF,
            timestampMs: 0x0102030405060708,
            steering: -0.8,
            throttle: 1,
            brake: 0.4,
            buttons: 0x3000);
        Assert.True(evaluator.Accept(latest));

        var output = evaluator.Evaluate(Timeout + TimeSpan.FromTicks(1));

        Assert.Equal(latest.Sequence, output.Sequence);
        Assert.Equal(latest.SessionId, output.SessionId);
        Assert.Equal(latest.TimestampMs, output.TimestampMs);
        Assert.Equal(0, output.Steering);
        Assert.Equal(0, output.Throttle);
        Assert.Equal(0, output.Brake);
        Assert.Equal(0u, output.Buttons);
    }

    [Theory]
    [InlineData(9)]
    [InlineData(10)]
    public void Accept_OlderOrDuplicateSequence_DoesNotReplaceLatest(uint sequence)
    {
        var evaluator = new ControlFrameFailSafeEvaluator(Timeout);
        var latest = ControlFrameTests.CreateFrame(sequence: 10, steering: 0.75);
        Assert.True(evaluator.Accept(latest));

        var accepted = evaluator.Accept(ControlFrameTests.CreateFrame(sequence: sequence));
        var output = evaluator.Evaluate(TimeSpan.Zero);

        Assert.False(accepted);
        Assert.Same(latest, output);
    }

    [Fact]
    public void Accept_NewerSequence_ReplacesLatestEvenAfterStaleNeutralization()
    {
        var evaluator = new ControlFrameFailSafeEvaluator(Timeout);
        Assert.True(evaluator.Accept(ControlFrameTests.CreateFrame(sequence: 10)));
        _ = evaluator.Evaluate(Timeout + TimeSpan.FromTicks(1));
        var newer = ControlFrameTests.CreateFrame(sequence: 11, steering: -0.5);

        var accepted = evaluator.Accept(newer);
        var output = evaluator.Evaluate(TimeSpan.Zero);

        Assert.True(accepted);
        Assert.Same(newer, output);
    }

    [Fact]
    public void Accept_OlderSequenceAfterStaleNeutralization_IsStillRejected()
    {
        var evaluator = new ControlFrameFailSafeEvaluator(Timeout);
        Assert.True(evaluator.Accept(ControlFrameTests.CreateFrame(sequence: 10)));
        _ = evaluator.Evaluate(Timeout + TimeSpan.FromTicks(1));

        var accepted = evaluator.Accept(ControlFrameTests.CreateFrame(sequence: 9));
        var output = evaluator.Evaluate(Timeout + TimeSpan.FromTicks(1));

        Assert.False(accepted);
        Assert.Equal(10u, output.Sequence);
    }

    [Fact]
    public void Constructor_NegativeTimeout_Throws()
    {
        Assert.Throws<ArgumentOutOfRangeException>(
            () => new ControlFrameFailSafeEvaluator(TimeSpan.FromTicks(-1)));
    }

    [Fact]
    public void Evaluate_NegativeAge_Throws()
    {
        var evaluator = new ControlFrameFailSafeEvaluator(Timeout);

        Assert.Throws<ArgumentOutOfRangeException>(
            () => evaluator.Evaluate(TimeSpan.FromTicks(-1)));
    }

    [Fact]
    public void Accept_NullFrame_Throws()
    {
        var evaluator = new ControlFrameFailSafeEvaluator(Timeout);

        Assert.Throws<ArgumentNullException>(() => evaluator.Accept(null!));
    }
}
