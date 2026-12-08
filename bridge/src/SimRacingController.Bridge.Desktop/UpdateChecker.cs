using System.Net.Http;
using System.Net.Http.Headers;
using System.Reflection;
using SimRacingController.Bridge.Core.Drive;

namespace SimRacingController.Bridge.Desktop;

/// <summary>
/// Fetches the published `version.json` update manifest and compares it
/// against this build. All failures are swallowed (returns null) — update
/// checks must never block or crash the bridge.
/// </summary>
internal static class UpdateChecker
{
    public const string ManifestUrl =
        "https://github.com/viswajith-vidyanand/ApexLink/releases/download/latest/version.json";

    private static readonly HttpClient Http = new()
    {
        Timeout = TimeSpan.FromSeconds(8),
    };

    /// <summary>Short git SHA baked in at publish time (empty for local builds).</summary>
    public static string CurrentBuild => GetMetadata("AppBuild");

    /// <summary>Product version with any `+sha` suffix stripped.</summary>
    public static string CurrentVersion
    {
        get
        {
            var informational = Assembly.GetExecutingAssembly()
                .GetCustomAttribute<AssemblyInformationalVersionAttribute>()
                ?.InformationalVersion ?? string.Empty;
            var core = informational.Split('+')[0].Split('-')[0];
            var digits = new string(core.TakeWhile(c => char.IsDigit(c) || c == '.').ToArray());
            return digits.Trim('.');
        }
    }

    private static string Token => GetMetadata("UpdateCheckToken");

    public static async Task<UpdateManifest?> FetchAsync(CancellationToken cancellationToken)
    {
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, ManifestUrl);
            request.Headers.UserAgent.ParseAdd("ApexLink-Updater");
            request.Headers.Accept.ParseAdd("application/json");
            if (Token.Length > 0)
            {
                request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", Token);
            }

            using var response = await Http.SendAsync(request, cancellationToken)
                .ConfigureAwait(false);
            if (!response.IsSuccessStatusCode)
            {
                return null;
            }

            var body = await response.Content.ReadAsStringAsync(cancellationToken)
                .ConfigureAwait(false);
            return UpdateManifest.Parse(body);
        }
        catch
        {
            return null;
        }
    }

    private static string GetMetadata(string key) =>
        Assembly.GetExecutingAssembly()
            .GetCustomAttributes<AssemblyMetadataAttribute>()
            .FirstOrDefault(metadata => metadata.Key == key)
            ?.Value ?? string.Empty;
}
