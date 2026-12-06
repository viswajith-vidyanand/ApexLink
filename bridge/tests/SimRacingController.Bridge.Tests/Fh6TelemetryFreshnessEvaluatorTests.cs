using SimRacingController.Bridge.Core.Telemetry;

namespace SimRacingController.Bridge.Tests;

public sealed class Fh6TelemetryFreshnessEvaluatorTests
{
    private static readonly TimeSpan Timeout = TimeSpan.FromMilliseconds(500);
    private readonly Fh6TelemetryFreshnessEvaluator evaluator = new(Timeout);

    [Fact]
    public void Evaluate_NoPacket_ReturnsUnavailable()
    {
        var state = evaluator.Evaluate(null, TimeSpan.Zero);

        Assert.Equal(Fh6TelemetryFreshness.Unavailable, state);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(250)]
    [InlineData(500)]
    public void Evaluate_RacingPacketWithinInclusiveTimeout_ReturnsLive(double ageMilliseconds)
    {
        var latest = Fh6PacketFactory.CreateTelemetry(isRaceOn: 1);

        var state = evaluator.Evaluate(latest, TimeSpan.FromMilliseconds(ageMilliseconds));

        Assert.Equal(Fh6TelemetryFreshness.Live, state);
    }

    [Fact]
    public void Evaluate_RacingPacketAfterTimeout_ReturnsStale()
    {
        var latest = Fh6PacketFactory.CreateTelemetry(isRaceOn: 1);

        var state = evaluator.Evaluate(latest, Timeout + TimeSpan.FromTicks(1));

        Assert.Equal(Fh6TelemetryFreshness.Stale, state);
    }

    [Fact]
    public void Evaluate_NotRacingPacketWithinTimeout_ReturnsNotRacingOrPaused()
    {
        var latest = Fh6PacketFactory.CreateTelemetry(isRaceOn: 0);

        var state = evaluator.Evaluate(latest, TimeSpan.FromMilliseconds(100));

        Assert.Equal(Fh6TelemetryFreshness.NotRacingOrPaused, state);
    }

    [Fact]
    public void Evaluate_AnyPacketAfterTimeout_ReturnsStaleEvenIfLastPacketWasNotRacing()
    {
        var latest = Fh6PacketFactory.CreateTelemetry(isRaceOn: 0);

        var state = evaluator.Evaluate(latest, Timeout + TimeSpan.FromTicks(1));

        Assert.Equal(Fh6TelemetryFreshness.Stale, state);
    }

    [Fact]
    public void Evaluate_UsesInjectedTimeout()
    {
        var evaluator = new Fh6TelemetryFreshnessEvaluator(TimeSpan.FromSeconds(2));
        var latest = Fh6PacketFactory.CreateTelemetry();

        var state = evaluator.Evaluate(latest, TimeSpan.FromMilliseconds(1500));

        Assert.Equal(Fh6TelemetryFreshness.Live, state);
    }
}
