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

                if (TryComputeSlip(latest, out var slip))
                {
                    writer.WriteBoolean("slip", slip);
                }
                else
                {
                    writer.WriteNull("slip");
                }

                writer.WriteBoolean("handbrake", latest.HandBrake > 0);

                if (float.IsFinite(latest.Fuel) && latest.Fuel is >= 0f and <= 1f)
                {
                    writer.WriteNumber("fuel", latest.Fuel);
                }
                else
                {
                    writer.WriteNull("fuel");
                }
            }
            else
            {
                writer.WriteNull("rpm");
                writer.WriteNull("maxRpm");
                writer.WriteNull("gear");
                writer.WriteNull("speedKph");
                writer.WriteNull("positionX");
                writer.WriteNull("positionZ");
                writer.WriteNull("slip");
                writer.WriteNull("handbrake");
                writer.WriteNull("fuel");
            }

            writer.WriteEndObject();
            writer.Flush();
        }

        return Encoding.UTF8.GetString(stream.ToArray());
    }

    private static bool TryComputeSlip(Fh6Telemetry telemetry, out bool slip)
    {
        float[] ratios =
        [
            telemetry.TireSlipRatioFrontLeft,
            telemetry.TireSlipRatioFrontRight,
            telemetry.TireSlipRatioRearLeft,
            telemetry.TireSlipRatioRearRight,
        ];

        var hasSlip = false;
        foreach (var ratio in ratios)
        {
            if (!float.IsFinite(ratio))
            {
                slip = false;
                return false;
            }

            if (MathF.Abs(ratio) > 1.0f)
            {
                hasSlip = true;
            }
        }

        slip = hasSlip;
        return true;
    }
}
