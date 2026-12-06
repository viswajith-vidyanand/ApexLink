using System.Buffers.Binary;
using SimRacingController.Bridge.Core.Telemetry;

namespace SimRacingController.Bridge.Tests;

internal static class Fh6PacketFactory
{
    internal const int PacketLength = 324;

    internal static byte[] CreateValidPacket()
    {
        var packet = new byte[PacketLength];

        WriteInt32(packet, 0, 1);
        WriteUInt32(packet, 4, 0x01020304);
        WriteSingle(packet, 8, 9000.5f);
        WriteSingle(packet, 12, 850.25f);
        WriteSingle(packet, 16, 4321.75f);
        WriteSingle(packet, 84, 0.1f);
        WriteSingle(packet, 88, -0.2f);
        WriteSingle(packet, 92, 0.3f);
        WriteSingle(packet, 96, -0.4f);
        WriteSingle(packet, 244, 1234.5f);
        WriteSingle(packet, 248, -67.25f);
        WriteSingle(packet, 252, 890.125f);
        WriteSingle(packet, 256, 42.75f);
        WriteSingle(packet, 288, 0.625f);
        WriteUInt16(packet, 312, 7);
        packet[314] = 3;
        packet[315] = 201;
        packet[316] = 17;
        packet[317] = 99; // Clutch is intentionally not exposed.
        packet[318] = 255;
        packet[319] = 5;
        packet[320] = unchecked((byte)-127);
        packet[321] = 111;
        packet[322] = 222;
        packet[323] = 0xAB; // Undocumented trailing byte must be ignored.

        return packet;
    }

    internal static Fh6Telemetry CreateTelemetry(int isRaceOn = 1)
    {
        var succeeded = Fh6TelemetryParser.TryParse(
            CreateValidPacket(),
            out var telemetry,
            out var error);

        Assert.True(succeeded, error);
        return telemetry! with { IsRaceOn = isRaceOn };
    }

    internal static void WriteSingle(byte[] packet, int offset, float value)
    {
        BinaryPrimitives.WriteInt32LittleEndian(
            packet.AsSpan(offset, sizeof(float)),
            BitConverter.SingleToInt32Bits(value));
    }

    private static void WriteInt32(byte[] packet, int offset, int value)
    {
        BinaryPrimitives.WriteInt32LittleEndian(packet.AsSpan(offset, sizeof(int)), value);
    }

    private static void WriteUInt32(byte[] packet, int offset, uint value)
    {
        BinaryPrimitives.WriteUInt32LittleEndian(packet.AsSpan(offset, sizeof(uint)), value);
    }

    private static void WriteUInt16(byte[] packet, int offset, ushort value)
    {
        BinaryPrimitives.WriteUInt16LittleEndian(packet.AsSpan(offset, sizeof(ushort)), value);
    }
}
