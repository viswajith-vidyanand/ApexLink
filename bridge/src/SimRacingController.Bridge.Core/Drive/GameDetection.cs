using System.Diagnostics;
using System.Runtime.InteropServices;

namespace SimRacingController.Bridge.Core.Drive;

/// <summary>
/// Canonical game identity shared between the desktop status pill, the
/// discovery responder, and the phone's live game-state channel.
/// </summary>
public sealed record DetectedGame(string Id, string DisplayName);

/// <summary>
/// Maps a running process name to a canonical game id + display label.
/// Keep this table ordered by priority (Forza titles before other games).
/// </summary>
public sealed record ProcessGameRule(
    string Pattern,
    string GameId,
    string DisplayName,
    bool PrefixOnly = false);

public static class DetectedGames
{
    public const string Fh6Id = "fh6";
    public const string SekiroId = "sekiro";

    public static readonly DetectedGame Fh6 = new(Fh6Id, "Forza Horizon 6");
    public static readonly DetectedGame Sekiro = new(SekiroId, "Sekiro: Shadows Die Twice");

    public static IReadOnlyList<DetectedGame> All { get; } = [Fh6, Sekiro];

    public static IReadOnlyList<ProcessGameRule> ProcessRules { get; } =
    [
        new("forzahorizon6", Fh6Id, "Forza Horizon 6"),
        new("forzahorizon5", Fh6Id, "Forza Horizon 5"),
        new("forzahorizon4", Fh6Id, "Forza Horizon 4"),
        new("forzamotorsport", Fh6Id, "Forza Motorsport"),
        new("forza_gaming", Fh6Id, "Forza Motorsport", PrefixOnly: true),
        new("sekiro", SekiroId, "Sekiro: Shadows Die Twice"),
    ];

    public static bool TryGet(string? id, out DetectedGame game)
    {
        if (!string.IsNullOrWhiteSpace(id))
        {
            foreach (var candidate in All)
            {
                if (string.Equals(candidate.Id, id.Trim(), StringComparison.OrdinalIgnoreCase))
                {
                    game = candidate;
                    return true;
                }
            }
        }

        game = null!;
        return false;
    }

    public static string? DisplayNameFor(string? id) =>
        TryGet(id, out var game) ? game.DisplayName : null;
}

/// <summary>
/// Detects the active supported game on Windows. Prefers the process that
/// owns the foreground window so alt-tabbing between two running games
/// reports the active one; otherwise falls back to process enumeration.
/// </summary>
public static class RunningGameDetector
{
    public static DetectedGame? DetectRunning()
    {
        var foreground = TryDetectForegroundGame();
        if (foreground is not null)
        {
            return foreground;
        }

        var processNames = new List<string>();
        foreach (var process in Process.GetProcesses())
        {
            try
            {
                processNames.Add(process.ProcessName);
            }
            catch
            {
                // Ignore restricted processes.
            }
            finally
            {
                process.Dispose();
            }
        }

        return DetectFromProcessNames(processNames);
    }

    public static DetectedGame? DetectFromProcessNames(IEnumerable<string> processNames)
    {
        ArgumentNullException.ThrowIfNull(processNames);
        var normalizedNames = processNames
            .Where(name => !string.IsNullOrWhiteSpace(name))
            .Select(NormalizeProcessName)
            .ToArray();

        foreach (var rule in DetectedGames.ProcessRules)
        {
            foreach (var name in normalizedNames)
            {
                if (Matches(name, rule))
                {
                    return new DetectedGame(rule.GameId, rule.DisplayName);
                }
            }
        }

        return null;
    }

    public static DetectedGame? MatchProcessName(string? processName)
    {
        if (string.IsNullOrWhiteSpace(processName))
        {
            return null;
        }

        var normalized = NormalizeProcessName(processName);
        foreach (var rule in DetectedGames.ProcessRules)
        {
            if (Matches(normalized, rule))
            {
                return new DetectedGame(rule.GameId, rule.DisplayName);
            }
        }

        return null;
    }

    private static string NormalizeProcessName(string processName)
    {
        var trimmed = processName.Trim();
        return trimmed.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)
            ? trimmed[..^4]
            : trimmed;
    }

    private static bool Matches(string processName, ProcessGameRule rule) =>
        rule.PrefixOnly
            ? processName.StartsWith(rule.Pattern, StringComparison.OrdinalIgnoreCase)
            : processName.Contains(rule.Pattern, StringComparison.OrdinalIgnoreCase);

    private static DetectedGame? TryDetectForegroundGame()
    {
        if (!OperatingSystem.IsWindows())
        {
            return null;
        }

        try
        {
            var handle = GetForegroundWindow();
            if (handle == IntPtr.Zero)
            {
                return null;
            }

            _ = GetWindowThreadProcessId(handle, out var processId);
            if (processId == 0)
            {
                return null;
            }

            using var process = Process.GetProcessById((int)processId);
            return MatchProcessName(process.ProcessName);
        }
        catch
        {
            // Foreground lookup is best-effort; process enumeration still runs.
            return null;
        }
    }

    [DllImport("user32.dll")]
    private static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);
}
