using System.Buffers.Binary;

namespace SimRacingController.Bridge.Core.Telemetry;

public static class Fh6TelemetryParser
{
    /// <summary>Canonical on-wire length including the trailing reserved byte.</summary>
    public const int PacketLength = 324;

    /// <summary>
    /// Shortest accepted frame. FH6 sends the full 324-byte frame; the
    /// documented FH4/FH5 layout ends at byte 322
    /// (NormalizedAIBrakeDifference), so 323-byte frames (trailing reserved
    /// byte omitted) also carry every field read here.
    /// </summary>
    public const int MinimumPacketLength = 323;

    public static bool TryParse(
        ReadOnlySpan<byte> packet,
        out Fh6Telemetry? telemetry,
        out string? error)
    {
        telemetry = null;

        if (packet.Length < MinimumPacketLength)
        {
            error = $"FH6 telemetry packet must be at least {MinimumPacketLength} bytes; received {packet.Length} bytes.";
            return false;
        }

        var engineMaxRpm = ReadSingle(packet, 8);
        var engineIdleRpm = ReadSingle(packet, 12);
        var currentEngineRpm = ReadSingle(packet, 16);
        var positionX = ReadSingle(packet, 244);
        var positionY = ReadSingle(packet, 248);
        var positionZ = ReadSingle(packet, 252);
        var speed = ReadSingle(packet, 256);

        error = ValidateFinite(engineMaxRpm, 8, nameof(Fh6Telemetry.EngineMaxRpm))
            ?? ValidateFinite(engineIdleRpm, 12, nameof(Fh6Telemetry.EngineIdleRpm))
            ?? ValidateFinite(currentEngineRpm, 16, nameof(Fh6Telemetry.CurrentEngineRpm))
            ?? ValidateFinite(positionX, 244, nameof(Fh6Telemetry.PositionX))
            ?? ValidateFinite(positionY, 248, nameof(Fh6Telemetry.PositionY))
            ?? ValidateFinite(positionZ, 252, nameof(Fh6Telemetry.PositionZ))
            ?? ValidateFinite(speed, 256, nameof(Fh6Telemetry.SpeedMetersPerSecond));

        if (error is not null)
        {
            return false;
        }

        telemetry = new Fh6Telemetry(
            IsRaceOn: ReadInt32(packet, 0),
            TimestampMs: BinaryPrimitives.ReadUInt32LittleEndian(packet[4..8]),
            EngineMaxRpm: engineMaxRpm,
            EngineIdleRpm: engineIdleRpm,
            CurrentEngineRpm: currentEngineRpm,
            TireSlipRatioFrontLeft: ReadSingle(packet, 84),
            TireSlipRatioFrontRight: ReadSingle(packet, 88),
            TireSlipRatioRearLeft: ReadSingle(packet, 92),
            TireSlipRatioRearRight: ReadSingle(packet, 96),
            PositionX: positionX,
            PositionY: positionY,
            PositionZ: positionZ,
            SpeedMetersPerSecond: speed,
            Fuel: ReadSingle(packet, 288),
            LapNumber: BinaryPrimitives.ReadUInt16LittleEndian(packet[312..314]),
            RacePosition: packet[314],
            Accel: packet[315],
            Brake: packet[316],
            HandBrake: packet[318],
            Gear: packet[319],
            Steer: unchecked((sbyte)packet[320]));

        return true;
    }

    private static int ReadInt32(ReadOnlySpan<byte> packet, int offset)
    {
        return BinaryPrimitives.ReadInt32LittleEndian(packet.Slice(offset, sizeof(int)));
    }

    private static float ReadSingle(ReadOnlySpan<byte> packet, int offset)
    {
        var bits = BinaryPrimitives.ReadInt32LittleEndian(packet.Slice(offset, sizeof(float)));
        return BitConverter.Int32BitsToSingle(bits);
    }

    private static string? ValidateFinite(float value, int offset, string name)
    {
        return float.IsFinite(value)
            ? null
            : $"Critical telemetry value {name} at offset {offset} must be finite; received {value}.";
    }
}
