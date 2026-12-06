namespace SimRacingController.Bridge.Core.Telemetry;

public enum Fh6TelemetryFreshness
{
    Unavailable,
    Live,
    Stale,
    NotRacingOrPaused,
}

public sealed class Fh6TelemetryFreshnessEvaluator(TimeSpan timeout)
{
    public Fh6TelemetryFreshness Evaluate(Fh6Telemetry? latestPacket, TimeSpan age)
    {
        if (latestPacket is null)
        {
            return Fh6TelemetryFreshness.Unavailable;
        }

        if (age > timeout)
        {
            return Fh6TelemetryFreshness.Stale;
        }

        return latestPacket.IsRaceOn == 1
            ? Fh6TelemetryFreshness.Live
            : Fh6TelemetryFreshness.NotRacingOrPaused;
    }
}
