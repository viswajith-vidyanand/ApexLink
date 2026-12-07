using SimRacingController.Bridge.Core.Drive;

namespace SimRacingController.Bridge.Tests;

public sealed class HudCaptureSettingsTests
{
    [Fact]
    public void TryCreate_ValidSettings_Succeeds()
    {
        var ok = HudCaptureSettings.TryCreate(
            enabled: true,
            mapLeft: "40",
            mapTop: "760",
            mapWidth: "220",
            mapHeight: "220",
            lightsSampleEnabled: true,
            lightsPixelX: "1500",
            lightsPixelY: "960",
            out var settings,
            out var error);

        Assert.True(ok, error);
        Assert.NotNull(settings);
        Assert.True(settings!.Enabled);
        Assert.Equal(40, settings.MapLeft);
        Assert.Equal(760, settings.MapTop);
        Assert.Equal(220, settings.MapWidth);
        Assert.Equal(220, settings.MapHeight);
        Assert.True(settings.LightsSampleEnabled);
        Assert.Equal(1500, settings.LightsPixelX);
        Assert.Equal(960, settings.LightsPixelY);
    }

    [Theory]
    [InlineData("-1", "0", "200", "200", false, "0", "0")]
    [InlineData("0", "0", "32", "200", false, "0", "0")]
    [InlineData("0", "0", "200", "2048", false, "0", "0")]
    [InlineData("0", "0", "200", "200", true, "bad", "0")]
    public void TryCreate_InvalidDimensionsOrPixels_Fails(
        string left,
        string top,
        string width,
        string height,
        bool lightsEnabled,
        string lx,
        string ly)
    {
        var ok = HudCaptureSettings.TryCreate(
            enabled: true,
            left,
            top,
            width,
            height,
            lightsEnabled,
            lx,
            ly,
            out var settings,
            out var error);

        Assert.False(ok);
        Assert.Null(settings);
        Assert.False(string.IsNullOrWhiteSpace(error));
    }

    [Theory]
    [InlineData(10, 20, 15, false)]
    [InlineData(60, 180, 90, true)]
    [InlineData(230, 230, 230, true)]
    public void HudIndicatorDetector_EvaluatesBrightnessThreshold(byte r, byte g, byte b, bool expected)
    {
        Assert.Equal(expected, HudIndicatorDetector.IsLit(r, g, b));
    }
}
