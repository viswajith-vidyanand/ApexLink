# ApexLink control protocol (SRC1 v1)

## Binary contract

One control frame is exactly **32 bytes**. Every multi-byte field is **little-endian**. There is no padding beyond the offsets below, and all reserved/unsupported values must be rejected rather than ignored.

| Offset | Size | Type | Field | Encoding |
|---:|---:|:---:|---|---|
| 0 | 4 | bytes | Magic | ASCII `SRC1` (`53 52 43 31`) |
| 4 | 1 | U8 | Version | Exactly `1` |
| 5 | 1 | U8 | Reserved flags | Exactly `0`; all bits are reserved |
| 6 | 4 | U32 | `sequence` | Sender sequence number |
| 10 | 4 | U32 | `sessionId` | Session correlation identifier; **not authentication** |
| 14 | 8 | U64 | `timestampMs` | Sender timestamp in milliseconds |
| 22 | 2 | I16 | Steering | `-32767` = full left, `0` = center, `32767` = full right |
| 24 | 2 | U16 | Throttle | `0` = released, `65535` = fully pressed |
| 26 | 2 | U16 | Brake | `0` = released, `65535` = fully pressed |
| 28 | 4 | U32 | Buttons | Standard button bitfield defined below |

The immutable .NET `ControlFrame` exposes `sequence` and `sessionId` as `uint`, `timestampMs` as `ulong`, steering as finite `double` in `-1..1`, throttle and brake as finite `double` in `0..1`, and buttons as `uint`.

Encoding multiplies steering by `32767` and throttle/brake by `65535`, rounding to the nearest integer with midpoint rounding away from zero. Decoding divides by the same scales. The only invalid on-wire steering value is `-32768`, because it decodes below `-1`.

A decoder rejects, without unsafe memory access or a malformed-input exception:

- any length other than 32 bytes, including an empty/null packet;
- incorrect magic or version;
- any nonzero reserved flag bit;
- steering raw value `-32768`;
- any unsupported/reserved button bit.

`ControlFrame` also rejects NaN, positive/negative infinity, and analog values outside their documented ranges before a frame can be encoded. The wire format uses integers for analog channels, so nonfinite floating-point values have no valid packet representation.

## Button bitfield

Bits use the standard XInput/ViGEm values. The complete supported mask is `0x0000F7FF`.

| Bit/mask | Xbox 360 button |
|---:|---|
| `0x0001` | D-pad Up |
| `0x0002` | D-pad Down |
| `0x0004` | D-pad Left |
| `0x0008` | D-pad Right |
| `0x0010` | Start |
| `0x0020` | Back |
| `0x0040` | Left Thumb |
| `0x0080` | Right Thumb |
| `0x0100` | Left Shoulder |
| `0x0200` | Right Shoulder |
| `0x0400` | Guide |
| `0x1000` | A |
| `0x2000` | B |
| `0x4000` | X |
| `0x8000` | Y |

`0x0800` and every bit above bit 15 are reserved/unsupported and cause rejection. Multiple supported bits may be set simultaneously. Each submission explicitly sets or releases every standard button so a missing bit cannot leave a previously pressed button stuck.

## Sequence and fail-safe behavior

`ControlFrameFailSafeEvaluator` implements numeric latest-sequence-wins filtering:

- The first frame is accepted.
- A subsequent frame is accepted only when `sequence` is strictly greater than the last accepted sequence.
- Older and duplicate frames never replace the latest frame.
- A sender must keep sequence numbers monotonically increasing within the evaluator lifetime; wrapping or restarting numbering requires recreating the control pipeline as part of a trusted session reset.

The evaluator accepts an arrival `age` and a configurable timeout. At age **less than or equal to** the timeout it returns the latest accepted frame unchanged. At age **greater than** the timeout it returns a frame with neutral steering, throttle, brake, and buttons while preserving the latest frame's `sequence`, `sessionId`, and `timestampMs`. Stale neutralization does not erase sequence history: old/duplicate input remains rejected, and only a newer sequence resumes live output. With no accepted frame, output is fully neutral with sequence/session/timestamp zero.

Consumers should measure age from receipt with a monotonic clock. The sender's `timestampMs` is preserved as metadata but is not a substitute for a local monotonic freshness measurement.

## Virtual Xbox 360 mapping and neutralization

`IVirtualGamepad` exposes `Submit(ControlFrame)`, `Neutralize()`, `IsReady`, and `Dispose` without exposing ViGEm types in Core. `VigemVirtualGamepad` maps:

- steering to left thumb X, scaled to `-32767..32767`;
- throttle to right trigger, scaled to `0..255`;
- brake to left trigger, scaled to `0..255`;
- every supported button bit to its named Xbox 360 button.

Automatic vendor reports are disabled; all values for one frame are applied before one report submission. Construction publishes a neutral report. `Neutralize()` resets the complete vendor report and publishes centered sticks, released triggers, and released buttons. `Dispose()` publishes that neutral report before disconnecting and releasing the ViGEm client, and is idempotent.

The official [`Nefarius.ViGEm.Client`](https://www.nuget.org/packages/Nefarius.ViGEm.Client/1.21.256) **1.21.256** package is used. NuGet currently lists it as the latest package version, and its `.NETStandard2.0` target is compatible with the bridge's `net10.0` projects. The managed package version is distinct from the installed ViGEmBus driver version.

## Manual `gamepad-smoke` verification

Run from the repository root:

```powershell
dotnet run --project 'bridge\src\SimRacingController.Bridge.Cli\SimRacingController.Bridge.Cli.csproj' -- gamepad-smoke
```

The command creates one real virtual Xbox 360 controller and performs exactly one finite sequence:

1. Center/released input for 750 ms.
2. 25% right steering plus 20% throttle for 750 ms.
3. Neutralize, disconnect, and exit.

There is no input loop. Automated tests use fake devices and never create a real controller.

**Real verification is still required in both places:**

1. Run `joy.cpl` to open **Windows Game Controllers**. Confirm that the virtual Xbox 360 controller appears, shows the gentle steering/right-throttle movement, returns to neutral, and disappears when the command exits.
2. In FH6's controller/input settings, select or otherwise allow the virtual Xbox 360 controller, repeat the smoke command, and confirm a small steering and throttle response followed by neutral. Avoid a simultaneous physical-controller binding that could obscure which device produced the response.

A successful CLI exit proves that ViGEm accepted creation/report/disconnect calls; it does **not** prove Windows Game Controllers display or FH6 gameplay behavior.

## Manual `drive` session

Start the combined controller and dashboard bridge on the private laptop network via the desktop companion (`SimRacingController.Bridge.Desktop`) or CLI:

```powershell
dotnet run --project 'bridge\src\SimRacingController.Bridge.Cli\SimRacingController.Bridge.Cli.csproj' -- drive <phoneIp> <sessionId>
```

`sessionId` must be a nonzero unsigned 32-bit integer and must match the phone session. When the desktop companion has no saved settings, it generates a random six-digit default session (`100000`-`999999`) once per process; match the phone session to the value shown by the bridge. Ports are:

- UDP `20128`: phone SRC1 control frames to the laptop. The v1 bridge still binds this socket on all interfaces and relies on the configured-phone source-IP filter below; binding it to the selected laptop LAN IP is future hardening work. On the phone side, Sekiro's external telemetry mod also sends its JSON directly to phone UDP `20128`; the bridge only mirrors Sekiro's game identity on `UDP 20132`.
- UDP `20127`: FH6 Data Out to the laptop. The bridge binds this socket to `127.0.0.1` only. Configure **Settings > HUD and Gameplay > Data Out** with IP `127.0.0.1` and port `20127`; avoid ports `5200-5300`.
- UDP `20129`: laptop dashboard JSON to the phone, throttled to at most 20 messages per second.
- UDP `20130`: optional cropped mini-map & calibrated HUD indicator stream (`SRM1 v1`, 4 Hz, documented in [map-capture-v1.md](map-capture-v1.md)).
- UDP `20132`: live active-game identity JSON from the laptop bridge to the phone on detection change plus a 2 Hz heartbeat, documented in [game-state-v1.md](game-state-v1.md). Outbound bridge → phone only; no PC inbound firewall rule is required.

The dashboard message has `type: "telemetry"`, `status` of `live`, `paused`, `stale`, or `unavailable`, and `timestampMs`. Live messages include numeric `rpm`, `maxRpm`, `speedKph`, `positionX`, `positionZ`, optional `fuel`, boolean `handbrake`, derived boolean `slip` (true when any finite tire slip ratio magnitude exceeds `1.0`), and formatted `gear`. Every value except `type`, `status`, and `timestampMs` is `null` when status is not live, so stale telemetry cannot masquerade as a current zero reading.

Wrong-session and older/duplicate control packets are ignored. Control packets are also ignored unless their source IP address equals the configured phone endpoint IP address, and FH6 telemetry packets are accepted only from loopback source addresses. Controls neutralize after 250 ms without a newer valid frame and again when the session ends (Ctrl+C in the CLI, Stop in the desktop companion, or disposal); in the desktop companion, stop the bridge to end the session and the controls will be neutralized. FH6 and GUI behavior still require physical verification.

## Security limitation

`sessionId` is only a correlation/routing value. It is **not authentication**, and SRC1 v1 provides no encryption, message authentication (no HMAC), integrity protection, or replay protection. Sequence filtering rejects stale numeric sequences but does not establish who sent a packet. The bridge additionally filters control packets to the configured phone source IP and FH6 telemetry to loopback sources, but source-IP filtering is not authentication either: a source address on a LAN can be spoofed, and the control socket remains bound on all interfaces in this version (see above) pending future work to bind it to the selected laptop LAN IP.

Complete trusted pairing and authentication before exposing this control path to an untrusted LAN. Until then, restrict it to localhost or a separately secured, trusted network path; do not treat possession of a `sessionId`, a random default session value, or a matching source IP as proof that a sender is authorized.
