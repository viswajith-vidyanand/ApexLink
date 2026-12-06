namespace SimRacingController.Bridge.Core.Telemetry;

/// <summary>
/// The supported subset of one Forza Horizon 6 Data Out packet.
/// </summary>
public sealed record Fh6Telemetry(
    int IsRaceOn,
    uint TimestampMs,
    float EngineMaxRpm,
    float EngineIdleRpm,
    float CurrentEngineRpm,
    float TireSlipRatioFrontLeft,
    float TireSlipRatioFrontRight,
    float TireSlipRatioRearLeft,
    float TireSlipRatioRearRight,
    float PositionX,
    float PositionY,
    float PositionZ,
    float SpeedMetersPerSecond,
    float Fuel,
    ushort LapNumber,
    byte RacePosition,
    byte Accel,
    byte Brake,
    byte HandBrake,
    byte Gear,
    sbyte Steer);
