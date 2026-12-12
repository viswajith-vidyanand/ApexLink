using SimRacingController.Bridge.Core.Drive;

namespace SimRacingController.Bridge.Tests;

public sealed class UpdateManifestTests
{
    private const string ManifestJson = """
        {
          "version": "1.2.0",
          "build": "abc1234",
          "publishedAt": "2026-12-08T00:00:00Z",
          "androidApkUrl": "https://example.com/ApexLink-android.apk",
          "windowsSetupUrl": "https://example.com/ApexLink-Setup-win-x64.exe",
          "windowsPortableUrl": "https://example.com/ApexLink-Bridge-win-x64.exe",
          "releaseUrl": "https://example.com/releases/tag/latest"
        }
        """;

    [Fact]
    public void Parse_ValidManifest_ExposesFields()
    {
        var manifest = UpdateManifest.Parse(ManifestJson);

        Assert.NotNull(manifest);
        Assert.Equal("1.2.0", manifest.Version);
        Assert.Equal("abc1234", manifest.Build);
        Assert.Contains("Setup", manifest.WindowsSetupUrl);
        Assert.Contains("/releases/tag/latest", manifest.ReleaseUrl);
    }

    [Theory]
    [InlineData("not json")]
    [InlineData("{}")]
    [InlineData("""{"version":"1.2.0"}""")]
    public void Parse_MalformedOrEmpty_ReturnsNull(string json)
    {
        Assert.Null(UpdateManifest.Parse(json));
    }

    [Fact]
    public void IsNewer_BuildDiffers_ReturnsTrue()
    {
        var manifest = UpdateManifest.Parse(ManifestJson)!;

        Assert.True(UpdateManifest.IsNewer(manifest, "def5678", "1.2.0"));
        Assert.False(UpdateManifest.IsNewer(manifest, "def5678", "1.3.0"));
        Assert.False(UpdateManifest.IsNewer(manifest, "abc1234deadbeef", "1.0.0"));
        Assert.False(UpdateManifest.IsNewer(manifest, "ABC1234", "1.0.0"));
    }

    [Fact]
    public void IsNewer_MissingBuildIds_FallsBackToVersionCompare()
    {
        var manifest = new UpdateManifest(
            "1.2.0",
            string.Empty,
            "https://example.com/app.apk",
            string.Empty,
            string.Empty,
            string.Empty,
            string.Empty);

        Assert.True(UpdateManifest.IsNewer(manifest, string.Empty, "1.1.9"));
        Assert.False(UpdateManifest.IsNewer(manifest, string.Empty, "1.2.0"));
        Assert.False(UpdateManifest.IsNewer(manifest, string.Empty, "2.0.0"));
    }

    [Theory]
    [InlineData("1.2.0", "1.1.9", 1)]
    [InlineData("1.2.0", "1.2.0", 0)]
    [InlineData("1.2", "1.2.0", 0)]
    [InlineData("2.0.0", "1.9.9", 1)]
    [InlineData("1.0.0", "2.0.0", -1)]
    public void CompareVersions_OrdersDottedNumerics(string a, string b, int sign)
    {
        Assert.Equal(sign, Math.Sign(UpdateManifest.CompareVersions(a, b)));
    }
}
