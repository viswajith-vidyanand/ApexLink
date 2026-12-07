using System.Buffers.Binary;

namespace SimRacingController.Bridge.Core.Drive;

/// <summary>
/// Binary framing for optional cropped mini-map JPEG and calibrated HUD indicator packets (SRM1 v1).
/// </summary>
public static class MapCapturePacketV1
{
    public const int HeaderLength = 14;
    public const int MaxPayloadBytes = 32768;
    public const byte Version = 1;
    public const byte FlagLightsKnown = 0x01;
    public const byte FlagLightsOn = 0x02;
    private const byte SupportedFlagMask = FlagLightsKnown | FlagLightsOn;

    public static byte[] Encode(
        uint sessionId,
        uint sequence,
        ReadOnlySpan<byte> imageBytes,
        bool? lightsOn = null)
    {
        if (sessionId == 0)
        {
            throw new ArgumentOutOfRangeException(nameof(sessionId), sessionId, "Session ID must be nonzero.");
        }

        if (imageBytes.IsEmpty || imageBytes.Length > MaxPayloadBytes)
        {
            throw new ArgumentOutOfRangeException(
                nameof(imageBytes),
                imageBytes.Length,
                $"Image payload must be 1 through {MaxPayloadBytes} bytes.");
        }

        byte flags = 0;
        if (lightsOn.HasValue)
        {
            flags |= FlagLightsKnown;
            if (lightsOn.Value)
            {
                flags |= FlagLightsOn;
            }
        }

        var packet = new byte[HeaderLength + imageBytes.Length];
        packet[0] = (byte)'S';
        packet[1] = (byte)'R';
        packet[2] = (byte)'M';
        packet[3] = (byte)'1';
        packet[4] = Version;
        packet[5] = flags;
        BinaryPrimitives.WriteUInt32LittleEndian(packet.AsSpan(6, 4), sessionId);
        BinaryPrimitives.WriteUInt32LittleEndian(packet.AsSpan(10, 4), sequence);
        imageBytes.CopyTo(packet.AsSpan(HeaderLength));
        return packet;
    }

    public static bool TryDecode(
        ReadOnlySpan<byte> packet,
        out MapCaptureFrame? frame,
        out string? error)
    {
        frame = null;
        error = null;

        if (packet.Length <= HeaderLength)
        {
            error = $"Map capture packet must exceed {HeaderLength} bytes; received {packet.Length}.";
            return false;
        }

        if (packet[0] != (byte)'S' ||
            packet[1] != (byte)'R' ||
            packet[2] != (byte)'M' ||
            packet[3] != (byte)'1')
        {
            error = "Map capture packet magic must be ASCII SRM1.";
            return false;
        }

        if (packet[4] != Version)
        {
            error = $"Unsupported map capture version {packet[4]}; expected {Version}.";
            return false;
        }

        var flags = packet[5];
        if ((flags & ~SupportedFlagMask) != 0)
        {
            error = $"Map capture flags contain unsupported bits 0x{flags & ~SupportedFlagMask:X2}.";
            return false;
        }

        var lightsKnown = (flags & FlagLightsKnown) != 0;
        var lightsOnFlag = (flags & FlagLightsOn) != 0;
        if (lightsOnFlag && !lightsKnown)
        {
            error = "Map capture packet cannot assert lightsOn without lightsKnown.";
            return false;
        }

        var payloadLength = packet.Length - HeaderLength;
        if (payloadLength > MaxPayloadBytes)
        {
            error = $"Map capture payload exceeds {MaxPayloadBytes} bytes.";
            return false;
        }

        var sessionId = BinaryPrimitives.ReadUInt32LittleEndian(packet.Slice(6, 4));
        if (sessionId == 0)
        {
            error = "Map capture sessionId must be nonzero.";
            return false;
        }

        var sequence = BinaryPrimitives.ReadUInt32LittleEndian(packet.Slice(10, 4));
        bool? lightsOn = lightsKnown ? lightsOnFlag : null;
        frame = new MapCaptureFrame(sessionId, sequence, lightsOn, packet[HeaderLength..].ToArray());
        return true;
    }
}

public sealed record MapCaptureFrame(
    uint SessionId,
    uint Sequence,
    bool? LightsOn,
    byte[] ImageBytes);
