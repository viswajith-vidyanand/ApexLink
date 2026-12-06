using System.Text;
using System.Text.Json;
using SimRacingController.Bridge.Core.Telemetry;

namespace SimRacingController.Bridge.Core.Drive;

public static class TelemetryStatusJson
{
    public static string Serialize(Fh6Telemetry? latest, Fh6TelemetryFreshness freshness)
    {
        using var stream = new MemoryStream();
        using (var writer = new Utf8JsonWriter(stream))
        {
            writer.WriteStartObject();
            writer.WriteString("type", "telemetry");
            writer.WriteString("status", freshness switch
            {
                Fh6TelemetryFreshness.Live => "live",
                Fh6TelemetryFreshness.Stale => "stale",
                Fh6TelemetryFreshness.NotRacingOrPaused => "paused",
                _ => "unavailable",
            });
            writer.WriteNumber("timestampMs", latest?.TimestampMs ?? 0);

            if (freshness == Fh6TelemetryFreshness.Live && latest is not null)
            {
                writer.WriteNumber("rpm", latest.CurrentEngineRpm);
                writer.WriteNumber("maxRpm", latest.EngineMaxRpm);
                writer.WriteString("gear", Fh6GearFormatter.Format(latest.Gear));
                writer.WriteNumber("speedKph", latest.SpeedMetersPerSecond * 3.6f);
                writer.WriteNumber("positionX", latest.PositionX);
                writer.WriteNumber("positionZ", latest.PositionZ);
            }
            else
            {
                writer.WriteNull("rpm");
                writer.WriteNull("maxRpm");
                writer.WriteNull("gear");
                writer.WriteNull("speedKph");
                writer.WriteNull("positionX");
                writer.WriteNull("positionZ");
            }

            writer.WriteEndObject();
            writer.Flush();
        }

        return Encoding.UTF8.GetString(stream.ToArray());
    }
}
