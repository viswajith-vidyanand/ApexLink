# Game state v1 (`UDP 20132`)

The Windows bridge monitors for a supported game and tells the phone which game is active so the mobile HUD can open or switch automatically. The notification is a small UTF-8 JSON datagram sent from the bridge to the phone on **UDP `20132`**.

> `UDP 20132` only carries game identity. It is not a control channel and does not carry telemetry. Sekiro telemetry still comes directly from the external mod to the phone on `UDP 20128`; Forza telemetry still flows through the bridge dashboard stream on `UDP 20129`.

## Payload

```json
{"type":"game_state","session":424242,"game":"fh6","name":"Forza Horizon 6"}
```

When no supported game is running:

```json
{"type":"game_state","session":424242,"game":null,"name":null}
```

| Field | Type | Meaning |
| --- | --- | --- |
| `type` | string | Always `"game_state"`. Foreign message types are ignored by the phone. |
| `session` | uint32 | Bridge session PIN. The phone ignores payloads from a different paired session. |
| `game` | string \| null | Canonical game id: `"fh6"` or `"sekiro"`. `null` means no supported game is currently running. |
| `name` | string \| null | Human-readable game title for UI status, or `null` when idle. |

Future games add new canonical ids to the same message. Clients must ignore unknown ids (keeping the current HUD/controls alive) instead of failing to parse the packet.

## Detection

The bridge checks for a supported game on a background task every `1 s` so process enumeration never blocks control frames:

- The process owning the foreground window wins, so alt-tabbing between two running games reports the active one.
- Otherwise, running processes are scanned in rule priority order.
- Matching is case-insensitive on the process name with a trailing `.exe` stripped.
- Process rules:
  - `forzahorizon6`, `forzahorizon5`, `forzahorizon4`, `forzamotorsport`, and prefix `forza_gaming` → `fh6` (`Forza Horizon 6` / matching Forza title label)
  - `sekiro` → `sekiro` (`Sekiro: Shadows Die Twice`)

The desktop companion's game pill and the LAN discovery reply (`UDP 20131`) use the same detector and canonical ids; discovery replies include an optional `game` field with the same value as above.

## Cadence

- The first detection result is broadcast immediately (no premature idle packet while the initial scan is still running).
- Every detected game change (including closing a game to `game: null`) is broadcast on the next loop tick.
- The current state is repeated as a heartbeat every `500 ms` (`2 Hz`).
- Broadcasts are best-effort UDP to the paired phone address (`UDP 20132`), updated from the source IP of the phone's valid control packets. Failed sends never stop the control loop.
- The desktop app also polls independently every `1.5 s` for its own status pill; the phone relies only on `UDP 20132` for live identity.

## Phone behavior

1. Connect and pair as before. Control (`UDP 20128`) and discovery (`UDP 20131`) are unchanged.
2. Start listening on `UDP 20132` after the control session opens and keep listening for the whole session.
3. Filter `type == "game_state"` and `session ==` the paired session; ignore malformed, foreign, or unknown-game payloads.
4. On connect, open the detected game's HUD automatically (no manual picker). If the bridge reports `game: null` before the connected banner finishes, fall back to the manual picker right away; if no usable state has arrived yet, show a short detection veil (~`1 s`) and open the picker only if that grace period expires without a supported game.
5. If a supported game starts while the fallback picker is open, auto-select it and dismiss the picker.
6. On a live game switch while the HUD is visible, rebind only the telemetry/map listeners for the new game and play that game's transition (Forza racing wipe or Sekiro sword-slash/title reveal) while the control session stays connected. Duplicate heartbeats for the current game are no-ops; rapid changes coalesce.
7. Players can still opt out of motion in Settings → Motion; the HUD then switches immediately without the interlude.

## Security

Like the rest of ApexLink v1, `UDP 20132` is unauthenticated plaintext UDP on the private LAN. `session` is a correlation value, not authentication. Treat the payload as a UI hint only; never use it for access control.
