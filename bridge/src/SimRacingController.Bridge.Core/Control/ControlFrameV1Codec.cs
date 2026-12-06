using System.Buffers.Binary;

namespace SimRacingController.Bridge.Core.Control;

/// <summary>
/// Safe little-endian encoder and decoder for the fixed 32-byte SRC1 control packet.
/// </summary>
public static class ControlFrameV1Codec
{
    public const int EncodedLength = 32;
    public const byte Version = 1;

    private const double SteeringScale = 32767;
    private const double PedalScale = 65535;

    public static byte[] Encode(ControlFrame frame)
    {
        ArgumentNullException.ThrowIfNull(frame);

        var packet = new byte[EncodedLength];
        packet[0] = (byte)'S';
        packet[1] = (byte)'R';
        packet[2] = (byte)'C';
        packet[3] = (byte)'1';
        packet[4] = Version;
        packet[5] = 0;

        BinaryPrimitives.WriteUInt32LittleEndian(packet.AsSpan(6), frame.Sequence);
        BinaryPrimitives.WriteUInt32LittleEndian(packet.AsSpan(10), frame.SessionId);
        BinaryPrimitives.WriteUInt64LittleEndian(packet.AsSpan(14), frame.TimestampMs);
        BinaryPrimitives.WriteInt16LittleEndian(
            packet.AsSpan(22),
            (short)Math.Round(frame.Steering * SteeringScale, MidpointRounding.AwayFromZero));
        BinaryPrimitives.WriteUInt16LittleEndian(
            packet.AsSpan(24),
            (ushort)Math.Round(frame.Throttle * PedalScale, MidpointRounding.AwayFromZero));
        BinaryPrimitives.WriteUInt16LittleEndian(
            packet.AsSpan(26),
            (ushort)Math.Round(frame.Brake * PedalScale, MidpointRounding.AwayFromZero));
        BinaryPrimitives.WriteUInt32LittleEndian(packet.AsSpan(28), frame.Buttons);

        return packet;
    }

    public static bool TryDecode(
        ReadOnlySpan<byte> packet,
        out ControlFrame? frame,
        out string? error)
    {
        frame = null;
        error = null;

        if (packet.Length != EncodedLength)
        {
            error = $"Control packet must be exactly {EncodedLength} bytes; received {packet.Length}.";
            return false;
        }

        if (packet[0] != (byte)'S' ||
            packet[1] != (byte)'R' ||
            packet[2] != (byte)'C' ||
            packet[3] != (byte)'1')
        {
            error = "Control packet magic must be ASCII SRC1.";
            return false;
        }

        if (packet[4] != Version)
        {
            error = $"Unsupported control packet version {packet[4]}; expected {Version}.";
            return false;
        }

        if (packet[5] != 0)
        {
            error = $"Control packet reserved flags must be zero; received 0x{packet[5]:X2}.";
            return false;
        }

        var steeringRaw = BinaryPrimitives.ReadInt16LittleEndian(packet.Slice(22, 2));
        if (steeringRaw < -32767)
        {
            error = "Control packet steering must be in the range -32767 through 32767.";
            return false;
        }

        var buttons = BinaryPrimitives.ReadUInt32LittleEndian(packet.Slice(28, 4));
        if ((buttons & ~ControlFrame.SupportedButtonMask) != 0)
        {
            error = $"Control packet buttons contain unsupported bits 0x{buttons & ~ControlFrame.SupportedButtonMask:X8}.";
            return false;
        }

        frame = new ControlFrame(
            BinaryPrimitives.ReadUInt32LittleEndian(packet.Slice(6, 4)),
            BinaryPrimitives.ReadUInt32LittleEndian(packet.Slice(10, 4)),
            BinaryPrimitives.ReadUInt64LittleEndian(packet.Slice(14, 8)),
            steeringRaw / SteeringScale,
            BinaryPrimitives.ReadUInt16LittleEndian(packet.Slice(24, 2)) / PedalScale,
            BinaryPrimitives.ReadUInt16LittleEndian(packet.Slice(26, 2)) / PedalScale,
            buttons);
        return true;
    }
}
