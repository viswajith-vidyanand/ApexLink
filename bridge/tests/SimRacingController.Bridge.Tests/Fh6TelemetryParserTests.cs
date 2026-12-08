using SimRacingController.Bridge.Core.Telemetry;

namespace SimRacingController.Bridge.Tests;

public sealed class Fh6TelemetryParserTests
{
    [Fact]
    public void TryParse_ValidLittleEndianPacket_ExposesEverySupportedField()
    {
        var packet = Fh6PacketFactory.CreateValidPacket();

        var succeeded = Fh6TelemetryParser.TryParse(
            packet,
            out var telemetry,
            out var error);

        Assert.True(succeeded, error);
        Assert.Null(error);
        Assert.NotNull(telemetry);
        Assert.Equal(1, telemetry.IsRaceOn);
        Assert.Equal(0x01020304u, telemetry.TimestampMs);
        Assert.Equal(9000.5f, telemetry.EngineMaxRpm);
        Assert.Equal(850.25f, telemetry.EngineIdleRpm);
        Assert.Equal(4321.75f, telemetry.CurrentEngineRpm);
        Assert.Equal(0.1f, telemetry.TireSlipRatioFrontLeft);
        Assert.Equal(-0.2f, telemetry.TireSlipRatioFrontRight);
        Assert.Equal(0.3f, telemetry.TireSlipRatioRearLeft);
        Assert.Equal(-0.4f, telemetry.TireSlipRatioRearRight);
        Assert.Equal(1234.5f, telemetry.PositionX);
        Assert.Equal(-67.25f, telemetry.PositionY);
        Assert.Equal(890.125f, telemetry.PositionZ);
        Assert.Equal(42.75f, telemetry.SpeedMetersPerSecond);
        Assert.Equal(0.625f, telemetry.Fuel);
        Assert.Equal((ushort)7, telemetry.LapNumber);
        Assert.Equal((byte)3, telemetry.RacePosition);
        Assert.Equal((byte)201, telemetry.Accel);
        Assert.Equal((byte)17, telemetry.Brake);
        Assert.Equal((byte)255, telemetry.HandBrake);
        Assert.Equal((byte)5, telemetry.Gear);
        Assert.Equal((sbyte)-127, telemetry.Steer);
    }

    [Fact]
    public void TryParse_ShortestPacketWithoutTrailingByte_ParsesAllFields()
    {
        var packet = Fh6PacketFactory.CreateValidPacket().AsSpan(0, 323).ToArray();

        var succeeded = Fh6TelemetryParser.TryParse(
            packet,
            out var telemetry,
            out var error);

        Assert.True(succeeded, error);
        Assert.Equal((byte)5, telemetry!.Gear);
        Assert.Equal(42.75f, telemetry.SpeedMetersPerSecond);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(322)]
    public void TryParse_WrongPacketLength_ReturnsClearFailureWithoutThrowing(int length)
    {
        var packet = new byte[length];

        var succeeded = Fh6TelemetryParser.TryParse(
            packet,
            out var telemetry,
            out var error);

        Assert.False(succeeded);
        Assert.Null(telemetry);
        Assert.NotNull(error);
        Assert.Contains("323", error, StringComparison.Ordinal);
        Assert.Contains(length.ToString(), error, StringComparison.Ordinal);
    }

    [Theory]
    [MemberData(nameof(NonFiniteCriticalValues))]
    public void TryParse_NonFiniteCriticalValue_ReturnsClearFailureWithoutThrowing(
        int offset,
        float invalidValue)
    {
        var packet = Fh6PacketFactory.CreateValidPacket();
        Fh6PacketFactory.WriteSingle(packet, offset, invalidValue);

        var succeeded = Fh6TelemetryParser.TryParse(
            packet,
            out var telemetry,
            out var error);

        Assert.False(succeeded);
        Assert.Null(telemetry);
        Assert.NotNull(error);
        Assert.Contains("finite", error, StringComparison.OrdinalIgnoreCase);
        Assert.Contains(offset.ToString(), error, StringComparison.Ordinal);
    }

    public static TheoryData<int, float> NonFiniteCriticalValues()
    {
        var data = new TheoryData<int, float>();
        int[] criticalOffsets = [8, 12, 16, 244, 248, 252, 256];

        foreach (var offset in criticalOffsets)
        {
            data.Add(offset, float.NaN);
            data.Add(offset, float.PositiveInfinity);
            data.Add(offset, float.NegativeInfinity);
        }

        return data;
    }
}
