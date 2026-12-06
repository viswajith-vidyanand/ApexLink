using SimRacingController.Bridge.Core.Control;

namespace SimRacingController.Bridge.Tests;

public sealed class ControlFrameTests
{
    [Fact]
    public void Constructor_ValidBoundaries_CreatesImmutableFrame()
    {
        var frame = new ControlFrame(
            sequence: 42,
            sessionId: 7,
            timestampMs: 123456789,
            steering: -1,
            throttle: 0,
            brake: 1,
            buttons: 0x00009001);

        Assert.Equal(42u, frame.Sequence);
        Assert.Equal(7u, frame.SessionId);
        Assert.Equal(123456789UL, frame.TimestampMs);
        Assert.Equal(-1, frame.Steering);
        Assert.Equal(0, frame.Throttle);
        Assert.Equal(1, frame.Brake);
        Assert.Equal(0x00009001u, frame.Buttons);
    }

    [Theory]
    [InlineData(double.NaN)]
    [InlineData(double.PositiveInfinity)]
    [InlineData(double.NegativeInfinity)]
    [InlineData(-1.0001)]
    [InlineData(1.0001)]
    public void Constructor_InvalidSteering_Throws(double steering)
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => CreateFrame(steering: steering));
    }

    [Theory]
    [InlineData(double.NaN)]
    [InlineData(double.PositiveInfinity)]
    [InlineData(double.NegativeInfinity)]
    [InlineData(-0.0001)]
    [InlineData(1.0001)]
    public void Constructor_InvalidThrottle_Throws(double throttle)
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => CreateFrame(throttle: throttle));
    }

    [Theory]
    [InlineData(double.NaN)]
    [InlineData(double.PositiveInfinity)]
    [InlineData(double.NegativeInfinity)]
    [InlineData(-0.0001)]
    [InlineData(1.0001)]
    public void Constructor_InvalidBrake_Throws(double brake)
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => CreateFrame(brake: brake));
    }

    [Theory]
    [InlineData(0x00000800u)]
    [InlineData(0x00010000u)]
    [InlineData(0x80000000u)]
    public void Constructor_UnsupportedButtonBits_Throws(uint buttons)
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => CreateFrame(buttons: buttons));
    }

    [Fact]
    public void NeutralControls_PreservesIdentityAndTimestamp()
    {
        var frame = CreateFrame(sequence: 99, sessionId: 123, timestampMs: 456789);

        var neutral = frame.NeutralControls();

        Assert.Equal(frame.Sequence, neutral.Sequence);
        Assert.Equal(frame.SessionId, neutral.SessionId);
        Assert.Equal(frame.TimestampMs, neutral.TimestampMs);
        Assert.Equal(0, neutral.Steering);
        Assert.Equal(0, neutral.Throttle);
        Assert.Equal(0, neutral.Brake);
        Assert.Equal(0u, neutral.Buttons);
    }

    internal static ControlFrame CreateFrame(
        uint sequence = 1,
        uint sessionId = 2,
        ulong timestampMs = 3,
        double steering = 0.25,
        double throttle = 0.5,
        double brake = 0.75,
        uint buttons = 0x1000) =>
        new(sequence, sessionId, timestampMs, steering, throttle, brake, buttons);
}
