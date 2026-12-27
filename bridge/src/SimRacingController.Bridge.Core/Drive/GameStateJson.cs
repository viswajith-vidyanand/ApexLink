using System.Text;
using System.Text.Json;

namespace SimRacingController.Bridge.Core.Drive;

/// <summary>
/// Serializes the live active-game notification sent from the bridge to the
/// phone's game-state UDP listener (default port 20132).
/// </summary>
public static class GameStateJson
{
    public static string Serialize(uint sessionId, DetectedGame? game)
    {
        using var stream = new MemoryStream();
        using (var writer = new Utf8JsonWriter(stream))
        {
            writer.WriteStartObject();
            writer.WriteString("type", "game_state");
            writer.WriteNumber("session", sessionId);
            if (game is null)
            {
                writer.WriteNull("game");
                writer.WriteNull("name");
            }
            else
            {
                writer.WriteString("game", game.Id);
                writer.WriteString("name", game.DisplayName);
            }

            writer.WriteEndObject();
            writer.Flush();
        }

        return Encoding.UTF8.GetString(stream.ToArray());
    }
}
