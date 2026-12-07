using SimRacingController.Bridge.Core.Drive;

namespace SimRacingController.Bridge.Tests;

public sealed class MapCapturePacketV1Tests
{
    [Theory]
    [InlineData(null)]
    [InlineData(false)]
    [InlineData(true)]
    public void EncodeAndDecode_RoundTripsPayloadAndLightsState(bool? lightsOn)
    {
        byte[] jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02, 0xFF, 0xD9];

        var packet = MapCapturePacketV1.Encode(42u, 99u, jpeg, lightsOn);
        var ok = MapCapturePacketV1.TryDecode(packet, out var frame, out var error);

        Assert.True(ok, error);
        Assert.Null(error);
        Assert.NotNull(frame);
        Assert.Equal(42u, frame!.SessionId);
        Assert.Equal(99u, frame.Sequence);
        Assert.Equal(lightsOn, frame.LightsOn);
        Assert.Equal(jpeg, frame.ImageBytes);
    }

    [Fact]
    public void Encode_RejectsInvalidSessionOrEmptyPayload()
    {
        byte[] jpeg = [0xFF, 0xD8];
        Assert.Throws<ArgumentOutOfRangeException>(() => MapCapturePacketV1.Encode(0, 1, jpeg));
        Assert.Throws<ArgumentOutOfRangeException>(() => MapCapturePacketV1.Encode(1, 1, []));
        Assert.Throws<ArgumentOutOfRangeException>(() =>
            MapCapturePacketV1.Encode(1, 1, new byte[MapCapturePacketV1.MaxPayloadBytes + 1]));
    }

    [Fact]
    public void TryDecode_RejectsMalformedPackets()
    {
        byte[] jpeg = [0xFF, 0xD8, 0xFF, 0xD9];
        var valid = MapCapturePacketV1.Encode(7u, 3u, jpeg, lightsOn: true);

        Assert.False(MapCapturePacketV1.TryDecode(valid[..10], out _, out _));

        var badMagic = (byte[])valid.Clone();
        badMagic[0] = (byte)'X';
        Assert.False(MapCapturePacketV1.TryDecode(badMagic, out _, out _));

        var badVersion = (byte[])valid.Clone();
        badVersion[4] = 9;
        Assert.False(MapCapturePacketV1.TryDecode(badVersion, out _, out _));

        var reservedFlag = (byte[])valid.Clone();
        reservedFlag[5] = 0x80;
        Assert.False(MapCapturePacketV1.TryDecode(reservedFlag, out _, out _));

        var lightsOnWithoutKnown = (byte[])valid.Clone();
        lightsOnWithoutKnown[5] = MapCapturePacketV1.FlagLightsOn;
        Assert.False(MapCapturePacketV1.TryDecode(lightsOnWithoutKnown, out _, out _));
    }
}
