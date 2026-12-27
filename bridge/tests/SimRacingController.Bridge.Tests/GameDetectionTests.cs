using System.Text.Json;
using SimRacingController.Bridge.Core.Drive;

namespace SimRacingController.Bridge.Tests;

public sealed class GameDetectionTests
{
    [Theory]
    [InlineData("ForzaHorizon6", DetectedGames.Fh6Id, "Forza Horizon 6")]
    [InlineData("ForzaHorizon6.exe", DetectedGames.Fh6Id, "Forza Horizon 6")]
    [InlineData("forzahorizon5", DetectedGames.Fh6Id, "Forza Horizon 5")]
    [InlineData("ForzaHorizon4", DetectedGames.Fh6Id, "Forza Horizon 4")]
    [InlineData("ForzaMotorsport", DetectedGames.Fh6Id, "Forza Motorsport")]
    [InlineData("Forza_Gaming.Desktop", DetectedGames.Fh6Id, "Forza Motorsport")]
    [InlineData("Sekiro", DetectedGames.SekiroId, "Sekiro: Shadows Die Twice")]
    [InlineData("sekiro.exe", DetectedGames.SekiroId, "Sekiro: Shadows Die Twice")]
    public void MatchProcessName_RecognizesSupportedGames(
        string processName,
        string expectedId,
        string expectedDisplayName)
    {
        var detected = RunningGameDetector.MatchProcessName(processName);

        Assert.NotNull(detected);
        Assert.Equal(expectedId, detected!.Id);
        Assert.Equal(expectedDisplayName, detected.DisplayName);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData("notepad")]
    [InlineData("ForzaHorizon")] // prefix-only "forza_gaming" must not match arbitrary Forza names
    public void MatchProcessName_IgnoresUnknownProcesses(string? processName)
    {
        Assert.Null(RunningGameDetector.MatchProcessName(processName));
    }

    [Fact]
    public void DetectFromProcessNames_PrefersForzaPriorityThenSekiro()
    {
        Assert.Equal(
            DetectedGames.Fh6Id,
            RunningGameDetector.DetectFromProcessNames(["chrome", "Sekiro", "ForzaHorizon5"])?.Id);
        Assert.Equal(
            "Forza Horizon 5",
            RunningGameDetector.DetectFromProcessNames(["ForzaHorizon4", "ForzaHorizon5"])?.DisplayName);
        Assert.Equal(
            DetectedGames.SekiroId,
            RunningGameDetector.DetectFromProcessNames(["explorer", "sekiro"])?.Id);
        Assert.Null(RunningGameDetector.DetectFromProcessNames(["explorer", "code"]));
    }

    [Fact]
    public void DetectedGames_RegistryLookupIsCaseInsensitive()
    {
        Assert.True(DetectedGames.TryGet(" FH6 ", out var fh6));
        Assert.Equal("Forza Horizon 6", fh6.DisplayName);
        Assert.True(DetectedGames.TryGet("Sekiro", out var sekiro));
        Assert.Equal(DetectedGames.SekiroId, sekiro.Id);
        Assert.Equal("Forza Horizon 6", DetectedGames.DisplayNameFor("fh6"));
        Assert.Null(DetectedGames.DisplayNameFor("unknown-game"));
        Assert.Null(DetectedGames.DisplayNameFor(null));
    }

    [Fact]
    public void GameStateJson_SerializesActiveGameAndNullState()
    {
        using var active = JsonDocument.Parse(
            GameStateJson.Serialize(42, new DetectedGame(DetectedGames.SekiroId, "Sekiro: Shadows Die Twice")));
        Assert.Equal("game_state", active.RootElement.GetProperty("type").GetString());
        Assert.Equal(42u, active.RootElement.GetProperty("session").GetUInt32());
        Assert.Equal("sekiro", active.RootElement.GetProperty("game").GetString());
        Assert.Equal("Sekiro: Shadows Die Twice", active.RootElement.GetProperty("name").GetString());

        using var idle = JsonDocument.Parse(GameStateJson.Serialize(42, null));
        Assert.Equal("game_state", idle.RootElement.GetProperty("type").GetString());
        Assert.Equal(42u, idle.RootElement.GetProperty("session").GetUInt32());
        Assert.Equal(JsonValueKind.Null, idle.RootElement.GetProperty("game").ValueKind);
        Assert.Equal(JsonValueKind.Null, idle.RootElement.GetProperty("name").ValueKind);
    }
}
