using System.Text.Json;
using SimRacingController.Bridge.Core.Drive;
using SimRacingController.Bridge.Core.Telemetry;

namespace SimRacingController.Bridge.Tests;

public sealed class TelemetryStatusJsonTests
{
    [Fact]
    public void LiveStatusContainsRealTelemetryValues()
    {
        var json = TelemetryStatusJson.Serialize(
            SampleTelemetry(),
            Fh6TelemetryFreshness.Live);
        using var document = JsonDocument.Parse(json);
        var root = document.RootElement;

        Assert.Equal("telemetry", root.GetProperty("type").GetString());
        Assert.Equal("live", root.GetProperty("status").GetString());
        Assert.Equal(123u, root.GetProperty("timestampMs").GetUInt32());
        Assert.Equal(6850, root.GetProperty("rpm").GetSingle());
        Assert.Equal(8000, root.GetProperty("maxRpm").GetSingle());
        Assert.Equal("4", root.GetProperty("gear").GetString());
        Assert.Equal(186.2, root.GetProperty("speedKph").GetDouble(), precision: 1);
        Assert.Equal(10, root.GetProperty("positionX").GetSingle());
        Assert.Equal(20, root.GetProperty("positionZ").GetSingle());
        Assert.False(root.GetProperty("slip").GetBoolean());
        Assert.False(root.GetProperty("handbrake").GetBoolean());
        Assert.Equal(0.5, root.GetProperty("fuel").GetDouble(), precision: 2);
    }

    [Fact]
    public void LiveStatusDetectsTireSlipAndHandbrakeAndDiscardsNonFiniteSlip()
    {
        var slipping = SampleTelemetry() with
        {
            TireSlipRatioRearLeft = -1.25f,
            HandBrake = 200,
        };
        var slippingJson = TelemetryStatusJson.Serialize(slipping, Fh6TelemetryFreshness.Live);
        using var slippingDoc = JsonDocument.Parse(slippingJson);
        Assert.True(slippingDoc.RootElement.GetProperty("slip").GetBoolean());
        Assert.True(slippingDoc.RootElement.GetProperty("handbrake").GetBoolean());

        var nanSlip = SampleTelemetry() with
        {
            TireSlipRatioFrontLeft = float.NaN,
            Fuel = float.PositiveInfinity,
        };
        var nanJson = TelemetryStatusJson.Serialize(nanSlip, Fh6TelemetryFreshness.Live);
        using var nanDoc = JsonDocument.Parse(nanJson);
        Assert.Equal(JsonValueKind.Null, nanDoc.RootElement.GetProperty("slip").ValueKind);
        Assert.Equal(JsonValueKind.Null, nanDoc.RootElement.GetProperty("fuel").ValueKind);
    }

    [Theory]
    [InlineData(Fh6TelemetryFreshness.Stale, "stale")]
    [InlineData(Fh6TelemetryFreshness.NotRacingOrPaused, "paused")]
    [InlineData(Fh6TelemetryFreshness.Unavailable, "unavailable")]
    public void NonLiveStatusesDiscardValues(Fh6TelemetryFreshness state, string expected)
    {
        var json = TelemetryStatusJson.Serialize(SampleTelemetry(), state);
        using var document = JsonDocument.Parse(json);
        var root = document.RootElement;

        Assert.Equal(expected, root.GetProperty("status").GetString());
        Assert.Equal(JsonValueKind.Null, root.GetProperty("rpm").ValueKind);
        Assert.Equal(JsonValueKind.Null, root.GetProperty("maxRpm").ValueKind);
        Assert.Equal(JsonValueKind.Null, root.GetProperty("gear").ValueKind);
        Assert.Equal(JsonValueKind.Null, root.GetProperty("speedKph").ValueKind);
        Assert.Equal(JsonValueKind.Null, root.GetProperty("positionX").ValueKind);
        Assert.Equal(JsonValueKind.Null, root.GetProperty("positionZ").ValueKind);
        Assert.Equal(JsonValueKind.Null, root.GetProperty("slip").ValueKind);
        Assert.Equal(JsonValueKind.Null, root.GetProperty("handbrake").ValueKind);
        Assert.Equal(JsonValueKind.Null, root.GetProperty("fuel").ValueKind);
    }

    private static Fh6Telemetry SampleTelemetry() => new(
        IsRaceOn: 1,
        TimestampMs: 123,
        EngineMaxRpm: 8000,
        EngineIdleRpm: 800,
        CurrentEngineRpm: 6850,
        TireSlipRatioFrontLeft: 0,
        TireSlipRatioFrontRight: 0,
        TireSlipRatioRearLeft: 0,
        TireSlipRatioRearRight: 0,
        PositionX: 10,
        PositionY: 0,
        PositionZ: 20,
        SpeedMetersPerSecond: 51.7222222f,
        Fuel: 0.5f,
        LapNumber: 1,
        RacePosition: 1,
        Accel: 200,
        Brake: 0,
        HandBrake: 0,
        Gear: 5,
        Steer: 0);
}
