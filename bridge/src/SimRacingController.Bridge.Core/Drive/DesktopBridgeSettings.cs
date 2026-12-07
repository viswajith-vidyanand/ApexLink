using System.Globalization;
using System.Security.Cryptography;
using System.Text.Json;

namespace SimRacingController.Bridge.Core.Drive;

public sealed record DesktopBridgeSettings(
    string PhoneIp,
    string SessionId,
    bool CaptureEnabled,
    int MapLeft,
    int MapTop,
    int MapWidth,
    int MapHeight,
    bool LightsSampleEnabled,
    int LightsPixelX,
    int LightsPixelY)
{
    private static readonly string DefaultSessionId =
        RandomNumberGenerator.GetInt32(100_000, 1_000_000).ToString(CultureInfo.InvariantCulture);

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
    };

    public static DesktopBridgeSettings Default => new(
        PhoneIp: "127.0.0.1",
        SessionId: DefaultSessionId,
        CaptureEnabled: false,
        MapLeft: HudCaptureSettings.Default.MapLeft,
        MapTop: HudCaptureSettings.Default.MapTop,
        MapWidth: HudCaptureSettings.Default.MapWidth,
        MapHeight: HudCaptureSettings.Default.MapHeight,
        LightsSampleEnabled: false,
        LightsPixelX: HudCaptureSettings.Default.LightsPixelX,
        LightsPixelY: HudCaptureSettings.Default.LightsPixelY);

    public static string GetDefaultFilePath()
    {
        var baseDir = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        if (string.IsNullOrWhiteSpace(baseDir))
        {
            baseDir = Path.GetTempPath();
        }

        return Path.Combine(baseDir, "SimRacingController", "desktop-settings.json");
    }

    public static DesktopBridgeSettings LoadOrDefault(string? filePath = null)
    {
        var path = string.IsNullOrWhiteSpace(filePath) ? GetDefaultFilePath() : filePath;
        try
        {
            if (!File.Exists(path))
            {
                return Default;
            }

            var json = File.ReadAllText(path);
            var loaded = JsonSerializer.Deserialize<DesktopBridgeSettings>(json, JsonOptions);
            if (loaded is null)
            {
                return Default;
            }

            return loaded with
            {
                PhoneIp = string.IsNullOrWhiteSpace(loaded.PhoneIp) ? Default.PhoneIp : loaded.PhoneIp.Trim(),
                SessionId = string.IsNullOrWhiteSpace(loaded.SessionId) ? Default.SessionId : loaded.SessionId.Trim(),
                MapLeft = Math.Max(0, loaded.MapLeft),
                MapTop = Math.Max(0, loaded.MapTop),
                MapWidth = Math.Clamp(loaded.MapWidth, HudCaptureSettings.MinMapDimension, HudCaptureSettings.MaxMapDimension),
                MapHeight = Math.Clamp(loaded.MapHeight, HudCaptureSettings.MinMapDimension, HudCaptureSettings.MaxMapDimension),
                LightsPixelX = Math.Max(0, loaded.LightsPixelX),
                LightsPixelY = Math.Max(0, loaded.LightsPixelY),
            };
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException)
        {
            return Default;
        }
    }

    public static bool TrySave(DesktopBridgeSettings settings, string? filePath = null)
    {
        ArgumentNullException.ThrowIfNull(settings);
        var path = string.IsNullOrWhiteSpace(filePath) ? GetDefaultFilePath() : filePath;
        string? tempPath = null;
        try
        {
            var directory = Path.GetDirectoryName(path);
            if (!string.IsNullOrWhiteSpace(directory))
            {
                Directory.CreateDirectory(directory);
            }

            var json = JsonSerializer.Serialize(settings, JsonOptions);
            var tempDirectory = string.IsNullOrWhiteSpace(directory) ? "." : directory;
            tempPath = Path.Combine(tempDirectory, $".tmp-{Guid.NewGuid():N}");
            File.WriteAllText(tempPath, json);
            File.Move(tempPath, path, overwrite: true);
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return false;
        }
        finally
        {
            if (tempPath is not null)
            {
                try
                {
                    if (File.Exists(tempPath))
                    {
                        File.Delete(tempPath);
                    }
                }
                catch
                {
                    // Best-effort cleanup must not change TrySave's bool result.
                }
            }
        }
    }
}
