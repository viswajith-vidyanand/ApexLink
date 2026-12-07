using SimRacingController.Bridge.Core.Drive;

namespace SimRacingController.Bridge.Tests;

public sealed class DesktopBridgeSettingsTests
{
    [Fact]
    public void SaveAndLoad_RoundTripsAndRecoversFromMissingOrCorruptFile()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), $"src-bridge-test-{Guid.NewGuid():N}");
        var path = Path.Combine(tempDir, "desktop-settings.json");

        try
        {
            Assert.Equal(DesktopBridgeSettings.Default, DesktopBridgeSettings.LoadOrDefault(path));

            var custom = new DesktopBridgeSettings(
                PhoneIp: "192.168.1.44",
                SessionId: "777",
                CaptureEnabled: true,
                MapLeft: 50,
                MapTop: 800,
                MapWidth: 240,
                MapHeight: 240,
                LightsSampleEnabled: true,
                LightsPixelX: 1620,
                LightsPixelY: 940);

            Assert.True(DesktopBridgeSettings.TrySave(custom, path));
            Assert.Equal(custom, DesktopBridgeSettings.LoadOrDefault(path));

            File.WriteAllText(path, "{invalid json");
            Assert.Equal(DesktopBridgeSettings.Default, DesktopBridgeSettings.LoadOrDefault(path));
        }
        finally
        {
            if (Directory.Exists(tempDir))
            {
                Directory.Delete(tempDir, recursive: true);
            }
        }
    }
}
