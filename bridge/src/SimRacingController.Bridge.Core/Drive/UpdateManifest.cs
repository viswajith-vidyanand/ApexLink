using System.Text.Json;

namespace SimRacingController.Bridge.Core.Drive;

/// <summary>
/// Parsed `version.json` release manifest published with every release
/// (see the publish-release job in .github/workflows/release.yml).
/// </summary>
public sealed record UpdateManifest(
    string Version,
    string Build,
    string AndroidApkUrl,
    string WindowsSetupUrl,
    string WindowsPortableUrl,
    string ReleaseUrl,
    string PublishedAt)
{
    public static UpdateManifest? Parse(string json)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object)
            {
                return null;
            }

            string Get(string name) =>
                root.TryGetProperty(name, out var value) &&
                value.ValueKind == JsonValueKind.String
                    ? value.GetString() ?? string.Empty
                    : string.Empty;

            var manifest = new UpdateManifest(
                Get("version"),
                Get("build"),
                Get("androidApkUrl"),
                Get("windowsSetupUrl"),
                Get("windowsPortableUrl"),
                Get("releaseUrl"),
                Get("publishedAt"));
            return manifest.AndroidApkUrl.Length == 0 &&
                manifest.WindowsSetupUrl.Length == 0 &&
                manifest.ReleaseUrl.Length == 0
                ? null
                : manifest;
        }
        catch (JsonException)
        {
            return null;
        }
    }

    /// <summary>
    /// A newer build is available when the manifest build hash differs from
    /// the running build (prefix match covers short/full SHA forms), falling
    /// back to dotted-version comparison when either build id is missing.
    /// </summary>
    public static bool IsNewer(
        UpdateManifest manifest,
        string currentBuild,
        string currentVersion)
    {
        if (CompareVersions(manifest.Version, currentVersion) < 0)
        {
            return false;
        }

        var manifestBuild = manifest.Build.Trim();
        var build = currentBuild.Trim();
        if (manifestBuild.Length > 0 && build.Length > 0)
        {
            var same = manifestBuild.Equals(build, StringComparison.OrdinalIgnoreCase) ||
                manifestBuild.StartsWith(build, StringComparison.OrdinalIgnoreCase) ||
                build.StartsWith(manifestBuild, StringComparison.OrdinalIgnoreCase);
            return !same;
        }

        return CompareVersions(manifest.Version, currentVersion) > 0;
    }

    /// <summary>Compares dotted numeric versions; missing parts count as 0.</summary>
    public static int CompareVersions(string a, string b)
    {
        var partsA = ParseParts(a);
        var partsB = ParseParts(b);
        var length = Math.Max(partsA.Length, partsB.Length);
        for (var i = 0; i < length; i++)
        {
            var diff = Part(partsA, i) - Part(partsB, i);
            if (diff != 0)
            {
                return diff;
            }
        }

        return 0;
    }

    private static int Part(int[] parts, int index) =>
        index < parts.Length ? parts[index] : 0;

    private static int[] ParseParts(string value)
    {
        var core = value.Split('+')[0].Split('-')[0];
        return core
            .Split('.', StringSplitOptions.RemoveEmptyEntries)
            .Select(part => int.TryParse(part, out var number) ? number : 0)
            .ToArray();
    }
}
