<div align="center">

# ApexLink

**Your phone. Your wheel.** ApexLink turns an Android or iPhone into a landscape steering wheel with analog pedals and a live Forza telemetry dash — paired over Wi-Fi, hotspot, or USB tether to a native Windows virtual Xbox 360 bridge for **Forza, PC racing sims, and browser games**.

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)
[![Release Builds](../../actions/workflows/release.yml/badge.svg)](../../actions/workflows/release.yml)

[![Download Windows Setup](https://img.shields.io/badge/Download-Windows%20Setup-1CE88A?style=for-the-badge&logo=windows&logoColor=00391D)](../../releases/latest/download/ApexLink-Setup-win-x64.exe)
[![Download Windows Portable](https://img.shields.io/badge/Download-Windows%20Portable-0C0B0C?style=for-the-badge&logo=windows&logoColor=white)](../../releases/latest/download/ApexLink-Bridge-win-x64.exe)
[![Download Android APK](https://img.shields.io/badge/Download-Android%20APK-3DDC84?style=for-the-badge&logo=android&logoColor=white)](../../releases/latest/download/ApexLink-android.apk)

[60-Second Setup](#60-second-setup) · [All Downloads](#download--install) · [Snapshots](#snapshots) · [Full Setup Guide](#quick-setup-guide) · [Controls & Safety](#controls--driving-ergonomics) · [Protocols](#architecture--wire-protocols)

</div>

---

## 60-Second Setup

1. **Install:** Download the **Windows Setup** file above on your PC and the **Android APK** on your phone (iPhone: build from source — see [Download & Install](#download--install)). Put both devices on the same Wi-Fi, phone hotspot, or USB tether.
2. **Start the bridge:** Open **ApexLink Bridge** on Windows (click **CALIBRATE** or **`PIN`** if you want to set a specific phone IPv4 or change the **Session PIN**), and click **CONNECT** (status transitions `Listening`, then `Connected · …` once the phone pairs; use **PAUSE** / **RESUME** or **STOP** anytime). Your virtual Xbox 360 controller is now active for **any XInput PC game or browser game**.
3. **Enable Forza telemetry *(optional — Forza only)*:** In Forza Horizon 4/5/6, go to **Settings → HUD and Gameplay → Data Out** and set **On**, IP `127.0.0.1` (or this PC's LAN IP — both are accepted), port `20127`.
4. **Connect & drive:** Open **ApexLink** on your phone — it opens on the **Connect Hub** (`Scan QR` / `LAN Scan` / `Manual IP`). Tap **`PAIR VIA QR CODE`** and scan the bridge's sidebar QR, pick your PC from **`LAN SCAN`**, or enter the PC IPv4 + Session ID manually and tap **`LAUNCH RACING CONTROLLER`**. ApexLink auto-detects the supported game running on your PC and opens its HUD automatically (falling back to a quick picker only when no game is detected); launch or alt-tab to another supported game and the phone HUD switches over with a game-specific transition while your controls keep working. Pick **GYRO / WHEEL / BUTTONS** and drive. *(For browser games such as LibreCorsa, click the game page once, tap any deck button like **`E-Brake`** or **`Shift +`** on your phone to wake the browser's Gamepad API, and select **`Controller`** as the active device.)*

> Stuck? The [full setup guide](#quick-setup-guide) covers firewall prompts, multiple network adapters, and the optional mini-map capture.

## Overview

Most phone-as-wheel apps look cluttered or force tiny buttons onto your screen. **ApexLink** uses a unified **AMOLED Motorsport** cockpit design built around deep AMOLED black surfaces, signal-red braking & shift redlines, signal-green throttle & steering telemetry, and crisp multi-segment tachometer LED bars:

- **Ergonomic landscape zones:** Steering owns one side, dynamic red **Brake** and green **Throttle** touch columns own the opposite side, and live **Forza Horizon 6** gear/RPM/speed telemetry anchors the center — with one-tap **Swap Sides** for left- or right-hand preference.
- **Native Windows Virtual Xbox 360 Bridge:** Pairs directly over UDP to emulate a standard Xbox 360 gamepad via **ViGEmBus** (`SimRacingController.Bridge.Desktop`), so **Forza**, PC sims, and **browser Gamepad API games** recognize your phone out of the box without Steam Input hacks.
- **Truthful live telemetry:** 24-segment mobile tachometer LED bar (12-segment on the Windows gauge card), gear shift pop, `km/h` speed, `SHIFT`, `SLIP`, optional `LIGHTS`, and faded mini-map (`UDP 20130` screen capture or automatic `POS TRAIL` coordinate ribbon). Unknown, stale, or paused states display muted `N/A` (gear/speed) or `—` (RPM/indicators) rather than misleading zeros.
- **Auto-detected game HUD & transitions:** the Windows bridge monitors the active window/processes for **Forza Horizon / Forza Motorsport** and **Sekiro: Shadows Die Twice**, streams the live game identity over `UDP 20132`, and the phone opens the matching HUD automatically. Launching or switching games plays a game-specific transition — a racing checkered/speed-line wipe for Forza or a sword-slash/title reveal for Sekiro — while the control session stays connected and only telemetry/map listeners are swapped. New games plug into the same detector + transition registry; motion opt-out swaps instantly.
- **Unified mobile + desktop aesthetic:** The Windows companion follows the Stitch **AMOLED Motorsport v3** design cleanly on pure black `#000000` with custom window chrome, rounded-rectangle `CONNECT` / `LINKING` / `CONNECTED` CTA, `PAUSE` / `STOP` controls, staggered letter-by-letter device title reveals (`charReveal`), QR `pulseRing` pairing card, clickable IP copying, `TEST RUMBLE` haptic stage shake, and a slide-over `CALIBRATE` drawer for adapter selection, Session PIN, HUD crop capture, and live session logs.

---

## Snapshots

### Mobile Controller (Android & iOS)

| Scan-to-Pair Launch Screen — Portrait (`390×844`) |
| :---: |
| ![Scan to Pair](docs/images/mobile-pairing-scan.png) |
| *The app opens here: tap `SCAN QR CODE` and point the camera at the bridge's pairing code, or enter the laptop IPv4 + Session ID manually. A successful scan/connect hands off to the controller; the top-bar back arrow disconnects and returns here.* |

| Control Deck Editor (`844×390`) |
| :---: |
| ![Control Deck Editor](docs/images/mobile-control-deck.png) |
| *Full-screen editor behind the footer `DECK` button: hold-to-press Full Pad (all 15 Xbox buttons) plus the `CUSTOMIZE` tab — presets, add/edit/remove quick slots, then `SAVE DECK`. The settings gear opens **Controller Studio** (`Layout` snap-grid HUD editor, `Gyro & Pedals`, and `LAN & UDP`).* |



| Phone Landscape · Gyro Steering (`844×390`) | Swapped Sides · Touch Wheel (`844×390`) |
| :---: | :---: |
| ![Phone Landscape Gyro](docs/images/mobile-phone-landscape.png) | ![Swapped Touch Wheel](docs/images/mobile-swapped-wheel.png) |
| *Gyro tilt steering (`DEMO DATA`), quick Horizon action deck, unified `GYRO \| WHEEL \| BUTTONS` rail.* | *Pedals swapped left, touch wheel right, live telemetry ribbon, active `SHIFT` and `SLIP` pills.* |

| Compact Phone · Button Steering (`568×320`) | Tablet Landscape (`1024×768`) |
| :---: | :---: |
| ![Compact Button Mode](docs/images/mobile-compact-568x320.png) | ![Tablet Touch Wheel](docs/images/mobile-tablet-1024x768.png) |
| *Holdable Left/Right steering with honest `—` waiting state and full touch targets.* | *Scaled layout cleanly preserved from compact phones up to tablets.* |

### Windows Companion Bridge (`.NET 10` WPF)

| Ready to Pair | Bridge Running (Live Gauges) | Slide-Over HUD Capture Drawer |
| :---: | :---: | :---: |
| ![Windows Bridge Ready](docs/images/desktop-bridge-stopped.png) | ![Windows Bridge Running](docs/images/desktop-bridge-running.png) | ![Windows Bridge HUD Capture](docs/images/desktop-bridge-capture.png) |
| *Frameless Stitch v3 companion (`ApexLink WIN · VIGEMBUS V1.22`, `1040×560`): top `CONNECT` / `PAUSE` / `STOP` header, staggered letter-reveal device headline (`No Device Linked`), 3 borderless floating status pills (`Xbox 360 #1`, `Forza UDP 20127`, PC IP), `PAIR ANDROID` QR card (`PIN`), and clean profile footer (`CALIBRATE`, `TEST RUMBLE`).* | *Bridge listening / paired (`LINKING` / `CONNECTED`): animated amber/emerald status pill with pulsing ring, live UDP packet counter, pulsing QR pairing frame, and active `PAUSE` / `STOP` controls.* | *Slide-over `SETTINGS & CALIBRATION` drawer (`CALIBRATE`): Phone IPv4, Session PIN, adapter switcher, UDP `20130` mini-map capture crop & headlight sampler, and live session log.* |

---

## Download & Install

> **Download, install, and drive — prebuilt `.exe` and `.apk` installers are published automatically to [GitHub Releases](../../releases) by the [Release Builds](../../actions/workflows/release.yml) workflow on every push to `main` or `v*` tag.**

### Option 1: Direct Download (Recommended)

| Platform | Download | What It Does |
| :--- | :--- | :--- |
| **Windows 10/11 (x64) Installer** | **[ApexLink-Setup-win-x64.exe](../../releases/latest/download/ApexLink-Setup-win-x64.exe)** | One-click Windows Setup: installs **ApexLink Bridge** + CLI (no `.NET` install needed), installs the **[ViGEmBus](https://github.com/nefarius/ViGEmBus/releases/tag/v1.22.0)** driver *(BSD 3-Clause)* if missing, adds app-scoped Firewall rules for UDP `20127`, `20128`, and `20131` (Private & Public networks for hotspots/USB tethering), and creates Start Menu / Desktop shortcuts. |
| **Windows 10/11 (x64) Portable** | **[ApexLink-Bridge-win-x64.exe](../../releases/latest/download/ApexLink-Bridge-win-x64.exe)** | Standalone single-file Windows `.exe` with zero installation — if ViGEmBus is missing on launch, click the built-in **`GET VIGEMBUS`** button in the app. |
| **Android Phone / Tablet** | **[ApexLink-android.apk](../../releases/latest/download/ApexLink-android.apk)** | Download directly on your Android device, tap to open, and allow **Install unknown apps** when prompted. |

> *Notes: Release workflow `.apk` files are signed with the repo's dedicated ApexLink release key (or the `ANDROID_KEYSTORE_BASE64` secrets when configured). If Android refuses an update over an older install ("App not installed" / signature mismatch from earlier per-build debug signatures), uninstall the old ApexLink **once**, then install fresh — future updates use a stable key and install over normally. Enable **Install via unknown apps** for your browser/file manager if prompted. For **iOS**, build `mobile/` on macOS with Xcode. Both clients check for updates shortly after launch (published `version.json` manifest on the rolling release) and prompt with a direct download when a newer build exists — while this repo is private, set an `UPDATE_CHECK_TOKEN` secret (fine-grained read-only token) or checks will silently find nothing.*
>
> **All builds & past versions:** Browse **[Releases](../../releases)** or **[Actions → Release Builds](../../actions/workflows/release.yml)**.

### Option 2: Build from Source

<details>
<summary>Expand build commands for Windows Bridge (.NET 10) and Mobile APK (Flutter)</summary>

#### Windows Bridge (`.NET 10 SDK` on Windows)
```powershell
# Run Desktop GUI directly
dotnet run --project bridge\src\SimRacingController.Bridge.Desktop\SimRacingController.Bridge.Desktop.csproj -c Release

# Or publish a standalone self-contained folder
dotnet publish bridge\src\SimRacingController.Bridge.Desktop\SimRacingController.Bridge.Desktop.csproj `
  -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true `
  -o dist\windows-bridge
```

#### Android APK (`Flutter ^3.14` + Android SDK)
```bash
cd mobile
flutter pub get
flutter build apk --release
# Output: mobile/build/app/outputs/flutter-apk/app-release.apk
```

</details>

---

## Quick Setup Guide

Both devices must be on the **same private, trusted Wi-Fi LAN**.

### 1. Start the Windows Bridge
1. Open **ApexLink Bridge** from the Start Menu / Desktop (or double-click portable **`ApexLink-Bridge-win-x64.exe`**).
2. Click the PC **`IP:20128`** pill in the hero bar to copy your PC's LAN IPv4 (or click **`CALIBRATE`** to open Settings & Calibration and press **`Switch IP ↻`** if your laptop has multiple network adapters).
3. *(Optional)* Enter your phone's Wi-Fi IPv4 into **Phone IPv4** and customize **Session PIN** inside the **`CALIBRATE`** drawer (`1–4294967295`), or simply scan the **PAIR ANDROID** QR card directly.
4. Click **`CONNECT`**. Confirm the badge shows `Listening` (`Connected · …` once paired), or open **`CALIBRATE`** to inspect live stream stats and `Virtual Xbox 360 controller ready.` in the session log.
5. Click the QR code card anytime to enlarge it cleanly (`SCAN TO CONNECT`).

> **Windows Firewall:** **`ApexLink-Setup-win-x64.exe`** adds app-scoped rules allowing **ApexLink Bridge** on UDP `20127` (Forza Data Out), `20128` (phone control), and `20131` (LAN Scan) across both Private Wi-Fi and Public networks (hotspot / USB tethering). Live game detection (`UDP 20132`) is outbound bridge → phone only, so it needs no PC inbound rule. If running the portable `.exe` or CLI directly on Windows, allow it on **both Private and Public** networks when prompted.

### 2. Forza, PC Games & Browser Games (e.g. LibreCorsa)
- **Forza Horizon (optional live phone telemetry):** Navigate to **Settings → HUD and Gameplay → Data Out**:
  - **Data Out:** `On`
  - **Data Out IP Address:** `127.0.0.1` (or this PC's LAN IP)
  - **Data Out IP Port:** `20127` *(avoid ports `5200–5300`, which Forza uses internally for its outgoing socket)*
- **Sekiro: Shadows Die Twice:** Launch the game on the laptop — the bridge detects `sekiro.exe` and tells the phone to switch to the Sekiro HUD automatically (Controls work as a standard virtual Xbox 360 pad). Optional live Sekiro telemetry is sent by an external mod directly to the phone's UDP `20128`; the bridge only mirrors game identity on UDP `20132`.
- **Any XInput PC game:** Works automatically as Xbox 360 Controller Slot 1 via **ViGEmBus** (`Left Stick X` = steer, `RT` = throttle, `LT` = brake, plus all 15 action deck buttons). Telemetry `UDP 20127` is optional; games without telemetry still receive full controls while the phone shows `—` waiting telemetry.
- **Browser games (`https://librecorsa.org/play`, etc.):**
  1. Click inside the browser game window so it has focus.
  2. **Tap any action button on your phone** (e.g. **`E-Brake`** = `A`, **`Shift +`** = `B`, **`Menu`** = `Start`) — Chromium / Edge / Firefox hide gamepads until a button press wakes the Web Gamepad API (tilting/pedals alone will not wake it).
  3. In **LibreCorsa**, open **Settings → Controls → Device**, switch **Active device** from `Keyboard` to **`Controller`**, keep **Controller input events** `OFF`, and optionally pick **`Forza style`** under *Controller → Buttons → Button layout*. On track, hold **Throttle (`RT`)** to launch and **`Cam` (`RB`)** to adjust seat view.

### 3. Pair & Drive on Your Phone
1. Launch **ApexLink** (Connect Hub launches immediately).
2. Tap **`PAIR VIA QR CODE`** under **Scan QR**, pick your PC automatically in **LAN Scan** (`UDP 20131`), or enter PC IPv4 + Session ID in **Manual IP**, then tap **`LAUNCH RACING CONTROLLER`**. The phone auto-selects whichever supported game is running on the PC; if none is detected within a moment, choose one manually — or leave the picker open and launch the game, and it will auto-select when it appears.
3. Pick your steering style (**`GYRO`**, **`WHEEL`**, or **`BUTTONS`**), open **Settings** (`Controller Studio`) to drag/resize HUD blocks, **Swap Pedals**, toggle **Haptic Gear Shift** or **Exponential Throttle**, feel **game rumble forwarded to your phone** from the virtual pad (the master **Haptic Feedback** toggle applies; desktop **TEST RUMBLE** buzzes the phone too), or calibrate gyro angle (`25°–90°`), and tap **Lock** before grid start to prevent accidental layout/mode taps mid-corner.

### 4. *(Optional)* Stream In-Game Mini-Map & Headlight Status
Click **`HUD CAPTURE`** on the Windows Bridge to slide open the capture drawer, enable **mini-map capture stream** (`UDP 20130`, `4 Hz`), and enter your HUD crop (`X/Y/Width/Height`) + optional headlight indicator pixel (`Light X/Y`), then press **`Test Capture Crop`**. Leaving it off automatically uses the built-in FH6 `POS TRAIL` ribbon.

---

## Controls & Driving Ergonomics

| Feature | Details |
| :--- | :--- |
| **3 Steering Modes** | **`GYRO`** (no on-screen wheel: brake owns the left edge, throttle the right edge, slim steer bar + `CENTER` recalibration in the dash; averaged neutral calibration, smoothing, and a 1.5° dead zone keep it stable — `WHEEL TURN X/Y` default, `FLAT TILT X/Z` optional), **`WHEEL`** (multi-touch drag wheel with elastic center return), and **`BUTTONS`** (multi-pointer hold left/right). |
| **Whole-Region Pedals** | Full vertical **Brake** (signal-red) and **Throttle** (signal-green) slide columns with calibrated ticks, leading fill caps, and optional exponential response (`v^1.5`) — immediate travel (`0–100%`), resetting to `0%` on release. Each pedal has a **lock toggle** (cleanly positioned bottom-right beside/below the readout): tap while holding a value to freeze the pedal there (amber readout + border); tap again to release to `0%`. Pause, disconnect, and mode resets always clear locks. |
| **Customizable Action Deck** | `2–8` configurable quick-hold slots in the Stitch footer layout — primary pair left (`E-Brake`, `Shift -`), icon utility well in the middle (`Lights`, `Map`, `Cam`, `Menu`), primary pair right (`Shift +`, amber `Rewind`) — with `Forza Race`, `Drift / Clutch`, and `Cruise / Explore` presets plus **Full Pad** access to all 15 Xbox 360 buttons (`A`, `B`, `X`, `Y`, `LB`, `RB`, `LS`, `RS`, `D-Pad`, `View`, `Menu`, `Guide`). |
| **Safety & Fail-Safes** | **Race Lock** guards mode/link/deck edits while keeping `PAUSE`, `RECENTER`, steering, pedals, and actions live. **Pause**, backgrounding, disconnect, or a `250 ms` UDP drop on Windows immediately neutralizes every axis, trigger, and button. |
| **Settings Persistence** | Last PC/Phone IPv4, `sessionId`, side swap, gyro calibration, action deck slots, and HUD crop coordinates persist locally on both devices. |

> **Security Notice:** `sessionId` is a routing/correlation ID, **not authentication or encryption**. Pairing is by the session code shown on your PC (QR or typed); the bridge learns your phone's IP from its first valid packet and then accepts control only from that source, and FH6 telemetry only from loopback. Control/map packets still travel as plaintext UDP — use this controller strictly on a **private, trusted local Wi-Fi network**.

---

## Architecture & Wire Protocols

```text
+-------------------------------------+       UDP 20128 (SRC1, 32 B @ 60 Hz)       +----------------------------------------+
|  Mobile App (Flutter: Android/iOS)  | -----------------------------------------> |  Windows Bridge (.NET 10 / WPF or CLI)   |
|  - Gyro / Touch Wheel / Buttons     |                                            |  - SimRacingController.Bridge.Desktop  |
|  - Analog Brake & Throttle Columns  |       UDP 20129 (Telemetry JSON @ 20 Hz)   |  - SimRacingController.Bridge.Cli      |
|  - 15-Button Horizon Action Deck    | <----------------------------------------- |  - Virtual Xbox 360 via ViGEmBus       |
|  - Live RPM/Gear/Speed + Mini-Map   |       UDP 20130 (SRM1 JPEG Capture @ 4 Hz) |  - 250 ms Fail-Safe Neutralizer        |
|  - Auto-Detected Game HUD           | <----------------------------------------- |  - Running Game Monitor (FH6/Sekiro)   |
+-------------------------------------+       UDP 20132 (Game State JSON @ 2 Hz)   +----------------------------------------+
                                                                                                   ^
                                                                                                   | UDP 20127 (FH6 Data Out, 324 B)
                                                                                                   v
                                                                                          Forza Horizon 6 (PC)
```

### Repository Structure
- `mobile/` — Flutter mobile controller (`control_session.dart`, `fh6_telemetry_client.dart`, `map_capture_client.dart`, `drive_settings.dart`, AMOLED Motorsport UI & widget/render tests).
- `bridge/` — .NET 10 solution (`SimRacingController.Bridge.slnx`):
  - `SimRacingController.Bridge.Core` — `SRC1` & `SRM1` binary codecs, FH6 324-byte parser, freshness/fail-safe evaluators, settings persistence.
  - `SimRacingController.Bridge.Gamepad` — `VigemVirtualGamepad` (`Nefarius.ViGEm.Client`), `GamepadSmokeRunner`, and `DriveSessionRunner`.
  - `SimRacingController.Bridge.Desktop` — Clutter-free frameless AMOLED Motorsport WPF companion (`1040×560`, QR pairing card, slide-over settings/GDI capture/log drawer, and Stitch v3 animations).
  - `SimRacingController.Bridge.Cli` — Headless CLI (`drive`, `gamepad-smoke`, standalone UDP `20127` monitor).
  - `SimRacingController.Bridge.Tests` — xUnit unit and UDP loopback integration suite.
- `protocol/` — Wire specs: [control-v1.md](protocol/control-v1.md), [fh6-data-out-v1.md](protocol/fh6-data-out-v1.md), [map-capture-v1.md](protocol/map-capture-v1.md), and [game-state-v1.md](protocol/game-state-v1.md).
- `tools/desktop_smoke.py` — Automated UI Automation (`pywinauto`) desktop smoke & snapshot check.
- `PRODUCT.md` & `DESIGN.md` — Product specification and **AMOLED Motorsport** design system.

---

## Verification & Development

### Automated Test Commands
```powershell
# 1. .NET Core, Gamepad, and UDP Loopback Suite
dotnet test bridge\SimRacingController.Bridge.slnx

# 2. Windows Desktop Release Build & UIA Smoke Check
dotnet build bridge\SimRacingController.Bridge.slnx -c Release
.venv\Scripts\python.exe tools\desktop_smoke.py

# 3. Flutter Static Analysis & Unit/Widget/Render Tests
cd mobile
flutter analyze
flutter test
```

### Hardware Verification Notes
Automated tests verify wire codecs (`SRC1`/`SRM1`), the 324-byte FH6 parser, freshness/fail-safe timing, virtual gamepad input mapping (with test doubles), UDP loopback sessions, Windows Desktop startup + ViGEmBus creation, and Flutter widget/layout rendering. Validate these on your physical hardware once paired:
1. Open Windows **`joy.cpl`** during `gamepad-smoke` or live `drive` to watch physical Xbox 360 stick/trigger/button movement.
2. Confirm Forza Horizon 6 gear mapping (`0 -> R`, `1 -> N`, `2+ -> raw - 1`) and your preferred phone gyro orientation (`FLAT TILT` vs `WHEEL TURN`) on track.
3. Fine-tune `Map X/Y/Width/Height` and `Light X/Y` coordinates in the **`HUD CAPTURE`** drawer for your PC screen resolution and HUD scale.
