using System.Buffers.Binary;
using SimRacingController.Bridge.Core.Control;

namespace SimRacingController.Bridge.Tests;

public sealed class ControlFrameV1CodecTests
{
    [Fact]
    public void Encode_NullFrame_Throws()
    {
        Assert.Throws<ArgumentNullException>(() => ControlFrameV1Codec.Encode(null!));
    }

    [Fact]
    public void Encode_ValidFrame_WritesExactLittleEndianContract()
    {
        var frame = new ControlFrame(
            sequence: 0x01020304,
            sessionId: 0x05060708,
            timestampMs: 0x090A0B0C0D0E0F10,
            steering: 1,
            throttle: 1,
            brake: 0,
            buttons: 0x00009001);

        var packet = ControlFrameV1Codec.Encode(frame);

        byte[] expected =
        [
            0x53, 0x52, 0x43, 0x31,
            0x01, 0x00,
            0x04, 0x03, 0x02, 0x01,
            0x08, 0x07, 0x06, 0x05,
            0x10, 0x0F, 0x0E, 0x0D, 0x0C, 0x0B, 0x0A, 0x09,
            0xFF, 0x7F,
            0xFF, 0xFF,
            0x00, 0x00,
            0x01, 0x90, 0x00, 0x00,
        ];
        Assert.Equal(expected, packet);
        Assert.Equal(32, packet.Length);
    }

    [Fact]
    public void TryDecode_ValidPacket_RoundTripsWithinQuantizationPrecision()
    {
        var original = ControlFrameTests.CreateFrame(
            sequence: uint.MaxValue,
            sessionId: 0xDEADBEEF,
            timestampMs: ulong.MaxValue,
            steering: -0.37,
            throttle: 0.2,
            brake: 0.91,
            buttons: 0x0000B333);
        var packet = ControlFrameV1Codec.Encode(original);

        var succeeded = ControlFrameV1Codec.TryDecode(packet, out var decoded, out var error);

        Assert.True(succeeded, error);
        Assert.Null(error);
        Assert.NotNull(decoded);
        Assert.Equal(original.Sequence, decoded.Sequence);
        Assert.Equal(original.SessionId, decoded.SessionId);
        Assert.Equal(original.TimestampMs, decoded.TimestampMs);
        Assert.Equal(original.Steering, decoded.Steering, 1.0 / 32767);
        Assert.Equal(original.Throttle, decoded.Throttle, 1.0 / 65535);
        Assert.Equal(original.Brake, decoded.Brake, 1.0 / 65535);
        Assert.Equal(original.Buttons, decoded.Buttons);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(31)]
    [InlineData(33)]
    [InlineData(1024)]
    public void TryDecode_WrongLength_ReturnsFailureWithoutThrowing(int length)
    {
        var succeeded = ControlFrameV1Codec.TryDecode(
            new byte[length], out var frame, out var error);

        Assert.False(succeeded);
        Assert.Null(frame);
        Assert.NotNull(error);
        Assert.Contains("32", error, StringComparison.Ordinal);
        Assert.Contains(length.ToString(), error, StringComparison.Ordinal);
    }

    [Fact]
    public void TryDecode_NullPacket_ReturnsFailureWithoutThrowing()
    {
        byte[] packet = null!;

        var succeeded = ControlFrameV1Codec.TryDecode(packet, out var frame, out var error);

        Assert.False(succeeded);
        Assert.Null(frame);
        Assert.NotNull(error);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(2)]
    [InlineData(3)]
    public void TryDecode_WrongMagic_ReturnsFailureWithoutThrowing(int offset)
    {
        var packet = CreateValidPacket();
        packet[offset] ^= 0xFF;

        AssertMalformed(packet, "magic");
    }

    [Theory]
    [InlineData(0)]
    [InlineData(2)]
    [InlineData(255)]
    public void TryDecode_WrongVersion_ReturnsFailureWithoutThrowing(byte version)
    {
        var packet = CreateValidPacket();
        packet[4] = version;

        AssertMalformed(packet, "version");
    }

    [Theory]
    [InlineData(1)]
    [InlineData(0x80)]
    [InlineData(0xFF)]
    public void TryDecode_NonzeroReservedFlags_ReturnsFailureWithoutThrowing(byte flags)
    {
        var packet = CreateValidPacket();
        packet[5] = flags;

        AssertMalformed(packet, "flags");
    }

    [Fact]
    public void TryDecode_SteeringBelowNegativeOne_ReturnsFailureWithoutThrowing()
    {
        var packet = CreateValidPacket();
        BinaryPrimitives.WriteInt16LittleEndian(packet.AsSpan(22), short.MinValue);

        AssertMalformed(packet, "steering");
    }

    [Theory]
    [InlineData(0x00000800u)]
    [InlineData(0x00010000u)]
    [InlineData(0x80000000u)]
    public void TryDecode_UnsupportedButtonBits_ReturnsFailureWithoutThrowing(uint buttons)
    {
        var packet = CreateValidPacket();
        BinaryPrimitives.WriteUInt32LittleEndian(packet.AsSpan(28), buttons);

        AssertMalformed(packet, "buttons");
    }

    private static byte[] CreateValidPacket() => ControlFrameV1Codec.Encode(
        ControlFrameTests.CreateFrame(steering: -1, throttle: 0, brake: 1));

    private static void AssertMalformed(byte[] packet, string errorFragment)
    {
        var succeeded = ControlFrameV1Codec.TryDecode(packet, out var frame, out var error);

        Assert.False(succeeded);
        Assert.Null(frame);
        Assert.NotNull(error);
        Assert.Contains(errorFragment, error, StringComparison.OrdinalIgnoreCase);
    }
}
