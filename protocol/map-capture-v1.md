# Sim Racing Controller mini-map & HUD capture protocol (SRM1 v1)

## Purpose

Forza Horizon 6 Data Out (`fh6-data-out-v1.md`) provides world X/Z coordinates for a position trail, but does not expose a rendered road map or headlight state. `SRM1 v1` carries an optional cropped mini-map JPEG and a calibrated HUD indicator flag from the Windows Desktop Bridge to the phone over UDP port `20130` at 4 Hz.

Steering (`SRC1` on UDP `20128`) and FH6 telemetry (`20127` / `20129`) never block on map capture. If capture is disabled, fails, or stops arriving for more than `1.5 s`, the phone automatically falls back to `POS TRAIL` (drawn from telemetry coordinates) and `LIGHTS —`.

## Binary contract

Each packet has a fixed **14-byte little-endian header** followed by **1 through 32,768 bytes** of JPEG image data:

| Offset | Size | Type | Field | Encoding |
|---:|---:|:---:|---|---|
| 0 | 4 | bytes | Magic | ASCII `SRM1` (`53 52 4D 31`) |
| 4 | 1 | U8 | Version | Exactly `1` |
| 5 | 1 | U8 | Flags | Bit `0` (`0x01`): `lightsKnown`; bit `1` (`0x02`): `lightsOn`; bits `2..7` reserved (`0`) |
| 6 | 4 | U32 | `sessionId` | Nonzero session correlation identifier; **not authentication** |
| 10 | 4 | U32 | `sequence` | Strictly increasing frame sequence |
| 14 | N | bytes | Payload | Cropped JPEG mini-map (`1 <= N <= 32768`) |

Decoders reject any packet that:

- has length `<= 14` bytes or payload `> 32768` bytes;
- has wrong magic or version;
- sets reserved flag bits (`0xFC`) or sets `lightsOn` (`0x02`) without `lightsKnown` (`0x01`);
- has `sessionId == 0`, mismatches the active session, or has `sequence <= lastAcceptedSequence`.

## Calibrated HUD limitations

- **Screen-region capture**: On Windows, `ScreenRegionCapturer` copies the configured desktop region with GDI `BitBlt`, downscales the longer edge to at most `160 px`, and encodes JPEG at quality `55`. Exclusive-fullscreen or DRM-protected windows, locked desktops, or mismatched display scaling can cause capture skips without disabling controller input.
- **Headlight pixel probe**: When enabled, `HudIndicatorDetector.IsLit` tests the configured screen pixel (`max(R, G, B) >= 165`). Because FH6 does not expose headlights in Data Out, pixel calibration must be matched to the player's HUD layout and resolution and verified against the physical game.
