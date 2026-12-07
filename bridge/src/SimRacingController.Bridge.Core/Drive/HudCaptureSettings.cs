namespace SimRacingController.Bridge.Core.Drive;

public sealed record HudCaptureSettings(
    bool Enabled,
    int MapLeft,
    int MapTop,
    int MapWidth,
    int MapHeight,
    bool LightsSampleEnabled,
    int LightsPixelX,
    int LightsPixelY)
{
    public const int MinMapDimension = 64;
    public const int MaxMapDimension = 1024;

    public static HudCaptureSettings Default => new(
        Enabled: false,
        MapLeft: 42,
        MapTop: 770,
        MapWidth: 220,
        MapHeight: 220,
        LightsSampleEnabled: false,
        LightsPixelX: 1500,
        LightsPixelY: 960);

    public static bool TryCreate(
        bool enabled,
        string? mapLeft,
        string? mapTop,
        string? mapWidth,
        string? mapHeight,
        bool lightsSampleEnabled,
        string? lightsPixelX,
        string? lightsPixelY,
        out HudCaptureSettings? settings,
        out string? error)
    {
        settings = null;
        error = null;

        if (!int.TryParse(mapLeft, out var left) || left < 0 ||
            !int.TryParse(mapTop, out var top) || top < 0)
        {
            error = "Mini-map X and Y offsets must be non-negative integers.";
            return false;
        }

        if (!int.TryParse(mapWidth, out var width) ||
            !int.TryParse(mapHeight, out var height) ||
            width is < MinMapDimension or > MaxMapDimension ||
            height is < MinMapDimension or > MaxMapDimension)
        {
            error = $"Mini-map width and height must be {MinMapDimension} through {MaxMapDimension} pixels.";
            return false;
        }

        var pixelX = 0;
        var pixelY = 0;
        if (lightsSampleEnabled)
        {
            if (!int.TryParse(lightsPixelX, out pixelX) || pixelX < 0 ||
                !int.TryParse(lightsPixelY, out pixelY) || pixelY < 0)
            {
                error = "Headlight pixel X and Y must be non-negative integers.";
                return false;
            }
        }
        else
        {
            _ = int.TryParse(lightsPixelX, out pixelX);
            _ = int.TryParse(lightsPixelY, out pixelY);
            pixelX = Math.Max(0, pixelX);
            pixelY = Math.Max(0, pixelY);
        }

        settings = new HudCaptureSettings(
            enabled,
            left,
            top,
            width,
            height,
            lightsSampleEnabled,
            pixelX,
            pixelY);
        return true;
    }
}

/// <summary>
/// Evaluates a calibrated HUD indicator pixel sample against an illumination threshold.
/// </summary>
public static class HudIndicatorDetector
{
    public static bool IsLit(byte red, byte green, byte blue, byte minChannelValue = 165) =>
        Math.Max(red, Math.Max(green, blue)) >= minChannelValue;
}
