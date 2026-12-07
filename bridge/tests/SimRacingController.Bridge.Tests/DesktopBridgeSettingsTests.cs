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

    [Fact]
    public void DefaultSessionId_IsRandomNumericAndStablePerProcess()
    {
        var first = DesktopBridgeSettings.Default;
        var second = DesktopBridgeSettings.Default;

        Assert.Equal(first.SessionId, second.SessionId);
        Assert.True(uint.TryParse(first.SessionId, out var sessionId));
        Assert.InRange(sessionId, 100_000u, 999_999u);
        Assert.NotEqual("42", first.SessionId);
    }

    [Fact]
    public void TrySave_OverwritesExistingFileAndLeavesNoTempFiles()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), $"src-bridge-test-{Guid.NewGuid():N}");
        var path = Path.Combine(tempDir, "desktop-settings.json");

        try
        {
            var first = CreateSettings("192.168.1.44", "777");
            var second = CreateSettings("192.168.1.45", "888");

            Assert.True(DesktopBridgeSettings.TrySave(first, path));
            Assert.True(DesktopBridgeSettings.TrySave(second, path));

            Assert.Equal(second, DesktopBridgeSettings.LoadOrDefault(path));
            Assert.Single(Directory.GetFiles(tempDir));
            Assert.Equal(path, Directory.GetFiles(tempDir)[0]);
            Assert.Empty(Directory.GetFiles(tempDir, "*.tmp"));
        }
        finally
        {
            if (Directory.Exists(tempDir))
            {
                Directory.Delete(tempDir, recursive: true);
            }
        }
    }

    [Fact]
    public void TrySave_WhenDestinationIsDirectory_ReturnsFalseAndLeavesNoTempFiles()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), $"src-bridge-test-{Guid.NewGuid():N}");
        var directoryAsTarget = Path.Combine(tempDir, "desktop-settings.json");

        try
        {
            Directory.CreateDirectory(directoryAsTarget);

            Assert.False(DesktopBridgeSettings.TrySave(
                CreateSettings("192.168.1.44", "777"),
                directoryAsTarget));

            Assert.True(Directory.Exists(directoryAsTarget));
            Assert.Empty(Directory.GetFiles(tempDir, "*", SearchOption.AllDirectories));
        }
        finally
        {
            if (Directory.Exists(tempDir))
            {
                Directory.Delete(tempDir, recursive: true);
            }
        }
    }

    private static DesktopBridgeSettings CreateSettings(string phoneIp, string sessionId) => new(
        PhoneIp: phoneIp,
        SessionId: sessionId,
        CaptureEnabled: true,
        MapLeft: 50,
        MapTop: 800,
        MapWidth: 240,
        MapHeight: 240,
        LightsSampleEnabled: true,
        LightsPixelX: 1620,
        LightsPixelY: 940);
}
