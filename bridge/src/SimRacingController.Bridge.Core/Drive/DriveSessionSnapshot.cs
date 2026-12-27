using SimRacingController.Bridge.Core.Telemetry;

namespace SimRacingController.Bridge.Core.Drive;

public sealed record DriveSessionSnapshot(
    ulong ControlPacketsAccepted,
    ulong ControlPacketsIgnored,
    double Steering,
    double Throttle,
    double Brake,
    uint Buttons,
    bool ControlsNeutral,
    Fh6TelemetryFreshness TelemetryState,
    float? Rpm,
    string? Gear,
    float? SpeedKph,
    ulong MapFramesSent,
    string? PairedPhoneAddress = null,
    double? ControlAgeSeconds = null,
    double? TelemetryAgeSeconds = null,
    ulong TelemetryPacketsReceived = 0,
    ulong TelemetryPacketsRejected = 0,
    string? TelemetryDiagnostic = null,
    double ControlPacketsPerSecond = 0,
    double TelemetryPacketsPerSecond = 0,
    string? ActiveGameId = null,
    string? ActiveGameName = null);
