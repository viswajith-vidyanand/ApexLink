# Forza Horizon 6 Data Out compatibility (v1)

## Official source

Forza Support Team, **Forza Horizon 6 "Data Out" Documentation**:
https://support.forza.net/hc/en-us/articles/51744149102611-Forza-Horizon-6-Data-Out-Documentation

FH6 sends one fixed-format, **324-byte**, little-endian UDP packet at the game's frame rate while driving. The bridge intentionally decodes only the subset below. All integer and floating-point fields are little-endian; `F32` means IEEE-754 binary32.

## Decoded offsets

| Offset | Type | Bridge property | Meaning |
|---:|:---:|---|---|
| 0 | S32 | `IsRaceOn` | 1 while racing; 0 in menus or when the race is stopped |
| 4 | U32 | `TimestampMs` | Game timestamp; may overflow to zero |
| 8 | F32 | `EngineMaxRpm` | Maximum engine RPM |
| 12 | F32 | `EngineIdleRpm` | Idle engine RPM |
| 16 | F32 | `CurrentEngineRpm` | Current engine RPM |
| 84 | F32 | `TireSlipRatioFrontLeft` | Normalized front-left tire slip ratio |
| 88 | F32 | `TireSlipRatioFrontRight` | Normalized front-right tire slip ratio |
| 92 | F32 | `TireSlipRatioRearLeft` | Normalized rear-left tire slip ratio |
| 96 | F32 | `TireSlipRatioRearRight` | Normalized rear-right tire slip ratio |
| 244 | F32 | `PositionX` | World-space X position in meters |
| 248 | F32 | `PositionY` | World-space Y position in meters |
| 252 | F32 | `PositionZ` | World-space Z position in meters |
| 256 | F32 | `SpeedMetersPerSecond` | Speed in meters per second |
| 288 | F32 | `Fuel` | Fuel level, 0.0 empty to 1.0 full |
| 312 | U16 | `LapNumber` | Number of laps completed |
| 314 | U8 | `RacePosition` | Current race position |
| 315 | U8 | `Accel` | Accelerator input, 0-255 |
| 316 | U8 | `Brake` | Brake input, 0-255 |
| 318 | U8 | `HandBrake` | Handbrake input, 0-255 |
| 319 | U8 | `Gear` | Raw current gear value |
| 320 | S8 | `Steer` | Steering input; -127 left, 0 center, 127 right |

Every other documented field is ignored, including clutch at offset 317 and the normalized driving-line/AI-braking values at offsets 321 and 322. **Byte 323 is an unknown trailing byte**: the official field list accounts for bytes 0-322 while declaring a total packet size of 324. The parser requires all 324 bytes but ignores byte 323.

A packet is rejected with a descriptive `TryParse` error when its length is not exactly 324 bytes or when any RPM, position, or speed value is NaN or infinite. Invalid input does not throw a parsing exception. Other ignored or non-critical values are not used for control decisions.

## Gear formatting

The formatter currently uses the conventional Forza mapping:

- raw `0` -> `R`
- raw `1` -> `N`
- raw `2` and above -> `raw - 1` (for example, raw `2` -> gear `1`)

**Verification gap:** this mapping is conventional, but the official FH6 article only calls the field "Current gear" and does not specify its enumeration. The mapping must still be verified against the physical FH6 game before it is treated as authoritative.

## Freshness behavior

`Fh6TelemetryFreshnessEvaluator` accepts an injectable timeout and evaluates the latest valid packet plus its arrival age:

| State | Condition |
|---|---|
| `Unavailable` | No valid packet has been received |
| `Live` | Latest packet has `IsRaceOn = 1` and age is at most the timeout (inclusive) |
| `NotRacingOrPaused` | Latest packet is within the timeout and does not report `IsRaceOn = 1` (the documented paused/stopped value is 0) |
| `Stale` | A packet exists but its age is greater than the timeout |

Timeout takes precedence over the last race state, so a listener eventually reports `Stale` even if the final received packet said `IsRaceOn = 0`. Invalid packets never replace the latest valid packet. The CLI uses a one-second timeout and monotonic arrival-time measurements.

The official notes say transmission stops during menus, pauses, replays, rewinds, and after finishing a race. Consequently, stale/unavailable is a communication/freshness indication, not proof of a specific game state.

No headlights, ABS, or TCS state is inferred from these fields.

## FH6 configuration

In FH6, open **Settings > HUD and Gameplay** and configure:

- **Data Out:** `On`
- **Data Out IP Address:** `127.0.0.1` when the bridge runs on the same PC
- **Data Out IP Port:** `20127`
- Allow the bridge through the firewall if needed.
- **Avoid ports 5200 through 5300**, because FH6 binds its outgoing socket in that range.

Run the listener from the repository root:

```powershell
& 'C:\Program Files\dotnet\dotnet.exe' run --project 'bridge\src\SimRacingController.Bridge.Cli\SimRacingController.Bridge.Cli.csproj'
```

An optional first argument selects another UDP port:

```powershell
& 'C:\Program Files\dotnet\dotnet.exe' run --project 'bridge\src\SimRacingController.Bridge.Cli\SimRacingController.Bridge.Cli.csproj' -- 20127
```

The CLI prints live RPM, formatted gear, and speed at at most five lines per second, and reports unavailable, not-racing/paused, or stale states without requiring a continuous packet stream. Press **Ctrl+C** to cancel and exit cleanly.
