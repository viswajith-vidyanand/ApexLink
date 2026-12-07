---
name: ApexLink (AMOLED Motorsport)
description: Dark motorsport landscape mobile controller and synchronized Windows WPF bridge built around deep AMOLED black surfaces, signal-red braking/redlines, signal-green throttle/telemetry, and crisp fluid instrumentation.
colors:
  amoled-black: "#000000"
  surface-lowest: "#000000"
  surface-low: "#0C0B0C"
  surface-container: "#121011"
  surface-high: "#1A1718"
  surface-highest: "#242022"
  outline-variant: "#2B2628"
  throttle-green: "#1CE88A"
  throttle-container: "#052E1A"
  on-throttle: "#00391D"
  on-surface: "#F3EFEF"
  on-surface-variant: "#A89F9F"
  caution-amber: "#FFB800"
  brake-red: "#FF3B4E"
  brake-red-bright: "#FF525C"
  brake-container: "#3D0A10"
  stop-crimson: "#BA0029"
typography:
  display:
    fontFamily: "Roboto, Segoe UI, system-ui, sans-serif"
    fontSize: "64px"
    fontWeight: 900
    lineHeight: 0.9
    letterSpacing: "0em"
    fontFeature: "tnum"
  headline:
    fontFamily: "Roboto, Segoe UI, system-ui, sans-serif"
    fontSize: "30px"
    fontWeight: 800
    lineHeight: 1.15
    letterSpacing: "0em"
  title:
    fontFamily: "Roboto, Segoe UI, system-ui, sans-serif"
    fontSize: "18px"
    fontWeight: 900
    lineHeight: 1.2
    letterSpacing: "0.05em"
  body:
    fontFamily: "Roboto, Segoe UI, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 600
    lineHeight: 1.4
    letterSpacing: "0em"
  label:
    fontFamily: "Roboto, Segoe UI, system-ui, sans-serif"
    fontSize: "10px"
    fontWeight: 800
    lineHeight: 1.2
    letterSpacing: "0.08em"
  mono:
    fontFamily: "Consolas, ui-monospace, monospace"
    fontSize: "11.5px"
    fontWeight: 400
    lineHeight: 1.45
    letterSpacing: "0em"
rounded:
  segment: "999px"
  control: "10px"
  pill: "999px"
  panel: "12px"
  dialog: "16px"
spacing:
  xs: "6px"
  sm: "8px"
  md: "10px"
  lg: "14px"
  xl: "22px"
components:
  pedal-throttle:
    backgroundColor: "{colors.surface-lowest}"
    fillColor: "{colors.throttle-green}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.panel}"
    padding: "14px"
  pedal-brake:
    backgroundColor: "{colors.surface-lowest}"
    fillColor: "{colors.brake-red}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.panel}"
    padding: "14px"
  panel-surface:
    backgroundColor: "{colors.surface-low}"
    textColor: "{colors.on-surface}"
    borderColor: "{colors.outline-variant}"
    rounded: "{rounded.panel}"
    padding: "10px"
  mode-sliding-thumb:
    backgroundColor: "{colors.on-surface}"
    textColor: "{colors.amoled-black}"
    trackColor: "{colors.surface-lowest}"
    rounded: "{rounded.pill}"
    height: "48px"
  deck-button-active:
    backgroundColor: "{colors.throttle-container}"
    textColor: "{colors.on-surface}"
    borderColor: "{colors.throttle-green}"
    rounded: "{rounded.control}"
    height: "48px"
    padding: "3px 6px"
  bridge-primary-button:
    backgroundColor: "{colors.throttle-green}"
    textColor: "{colors.on-throttle}"
    borderColor: "{colors.on-surface}"
    rounded: "{rounded.control}"
    padding: "9px 20px"
---

# Design System: ApexLink (AMOLED Motorsport)

## Overview

**Creative North Star: "AMOLED Motorsport"**

ApexLink pairs a landscape mobile driving deck with a matching Windows WPF Xbox 360 companion bridge under a unified **AMOLED Motorsport** telemetry language. Instead of decorative neons or unstyled desktop forms, both apps share deep AMOLED Black (`#000000`) grounds, Surface Low (`#0C0B0C`) instrument cards, `1px` Outline Variant (`#2B2628`) borders, Brake Red (`#FF3B4E`) braking & redlines, Throttle Green (`#1CE88A`) throttle & active telemetry, and multi-segment tachometer LED bars.

Every state communicates through explicit text labels, LED pips, border weight, and surface fill together—never color alone—and unknown or stale telemetry renders as muted `N/A` (gear/speed) or an em dash (`—`, RPM/indicators) rather than a fabricated zero or inactive state.

**Key Characteristics:**
- Dark AMOLED black surfaces tailored for glare-free driving beside a PC monitor or TV.
- Unified desktop-to-mobile grammar: `#000000` ground, `#0C0B0C` `12px` cards, `#2B2628` hairlines, `#1CE88A` throttle/CTA green, `#FF3B4E` brake/redline red.
- Multi-segment tachometer LEDs (12 segments on mobile and Windows) stepping cleanly through Throttle Green → Caution Amber → Brake Red.
- Dynamic flat whole-column pedal wells with scale ticks and crisp illuminated level caps, plus fluid damped animations that automatically collapse when system Reduce Motion is active.

## Colors

### Primary & Action Roles
- **Throttle Green (`#1CE88A`)** over **Throttle Container (`#052E1A`)**: Owns the full-column Throttle pedal border/fill, flat wheel and gyro markers, desktop `START BRIDGE` / `RUNNING` state, live `TELEMETRY LIVE` indicator, and pressed Xbox action tiles.
- **Brake Red (`#FF3B4E`)** over **Brake Container (`#3D0A10`)**: Owns the full-column Brake pedal border/fill, wheel 12-o'clock center marker, high-RPM shift redline LEDs, gear numeral, and active `SHIFT` badge.
- **Caution Amber (`#FFB800`)**: Reserved strictly for caution/warning states (`SLIP`, offline/waiting telemetry, Race Lock active state, Pause icon, and desktop Private LAN warning).

### Neutral Hierarchy
- **AMOLED Black (`#000000`)**: Root app background and DWM native dark Windows 11 caption.
- **Surface Low (`#0C0B0C`)**: Primary instrument panels (`SteeringPanel`, `DashboardPanel`, desktop setup and telemetry cards).
- **Surface High (`#1A1718`)**: Tactile resting buttons, deck tiles, and interactive desktop pills.
- **Surface Lowest (`#000000`)**: Sunken segmented mode track, LED tachometer housing, desktop inputs, and collapsible `LOG` drawer.
- **Outline Variant (`#2B2628`)**: Crisp `1px` resting frame borders across mobile and Windows desktop.
- **On Surface (`#F3EFEF`)**: High-contrast Speed numerals, steering wheel rim, sliding mode thumb, and pressed focus borders.
- **On Surface Variant (`#A89F9F`)**: Secondary field labels, unit captions, unavailable `—` indicator ink.
- **Stop Crimson (`#BA0029`)**: Active `STOP BRIDGE` CTA when the virtual Xbox 360 driver is running.

### Named Rules
**The Truthful State Rule.** Color never stands alone and unknown telemetry never wears an active or off state. Unknown indicators print `—` with a muted LED pip (unknown gear/speed print smaller muted `N/A`); live inactive indicators brighten their outline; active warnings fill unambiguously with Brake Red, Caution Amber, or Throttle Green containers.

**The Whole-Region Pedal Rule.** Brake and throttle own full vertical columns on pure-black wells with full red/green borders and translucent fills rising to `#FF3B4E` and `#1CE88A` accents so peripheral vision distinguishes them instantaneously.

## Typography

**Display & UI Font:** `Roboto` (Android/iOS) / `Segoe UI` (Windows desktop)
**Monospace Data Font:** `Consolas` (Windows collapsible `LOG` drawer)

### Hierarchy
- **Display** (`900` weight, `64px`, `0.9` line-height): Active Gear numeral inside mobile `DashboardPanel` and Windows `FORZA HORIZON 6 · DATA OUT` card, paired with a slim `28px` Throttle Green / Brake Red underline.
- **Headline** (`800` weight, `30–34px`): Digital speedometer (`km/h`) in both mobile and desktop readouts.
- **Title** (`800–900` weight, `15–22px`): Pedal headings (`BRAKE`, `THROTTLE`), wheel steer percentage (`22px`), and Windows `APEXLINK BRIDGE` header (`15px`).
- **Body** (`600–700` weight, `12–14px`): Desktop inputs (`14px`), RPM telemetry counter (`12px` tabular), and settings controls.
- **Label** (`800–900` weight, `8–10px`, `0.06–0.12em` letter-spacing, uppercase): Sliding mode tabs, indicator LED chips, and deck button captions.

## Layout & Elevation

Zero decorative neon drop shadows, zero frosted blur clutter—visual hierarchy is built cleanly from stepped luminance wells (`#000000` sunken wells < `#050505` canvas < `#0C0B0C` instrument cards < `#1A1718` raised tiles) and `1px–2px` stroke shifts on focus or pointer hold.

- **Mobile Landscape Cockpit:** Slim `42–48px` top bar (back/link, `LAN` status pill, `Settings` opening **Controller Studio**, `Race Lock`, `PAUSE`, centered `ApexLink · FH6` identity, pill `GYRO | WHEEL | BUTTONS` track), mode-adaptive main canvas (`gyro`: Brake / Telemetry with Gear+Speed above Gyro Tilt HUD / Throttle; `wheel` & `buttons`: Steering / Telemetry / Brake / Throttle, mirroring cleanly when Swapped), and a `42–48px` grouped action footer with `DECK`.
- **Connect Hub & Controller Studio:** Portrait-or-landscape launch screen with `Scan QR`, `LAN Scan` (`UDP 20131` discovery), and `Manual IP` tabs, plus a full-screen **Controller Studio** (`Layout`, `Gyro & Pedals`, `LAN & UDP`) with interactive grid snap-drag HUD editing.
- **Windows Bridge (`1040x560`, min `920x500`):** Minimal 3-section frameless `WindowChrome` layout matching Stitch v3 `windows_companion_receiver_amoled/code.html` — top header (`ApexLink` helmet badge, pulsing status pill, `12px`-radius `CONNECT`/`LINKING`/`CONNECTED` CTA, `19px`-radius `PAUSE` & `STOP` pills, and circular `-` / expand / `×` chrome); 12-column hero stage pairing a staggered letter-by-letter `DeviceNamePanel` + 3 borderless `#0C0B0C` floating status pills on the left with a borderless `PAIR ANDROID` QR card (`QrPulseRing`) on the right; profile + `CALIBRATE` + `TEST RUMBLE` (`rumbleShake`) footer; and a slide-over `SETTINGS & CALIBRATION` drawer (`Phone IPv4`, `Session PIN`, adapter switch, UDP `20130` crop capture, and live session log).

## Shapes & Motion

- **Panels, Pedals & Cards:** `12px` panel corners (`10px` interactive buttons/inputs, pill-shaped mode track/LED bar/indicators, `16px` dialogs).
- **Motion System (`DriveMotion` & WPF `Storyboards`):** Honors OS Reduce Motion (`MediaQuery.disableAnimationsOf`) automatically.

| Token | Duration & Curve | Purpose |
|---|---|---|
| `pedal-fill` | `48–75ms`, `easeOutCubic` | Dynamic pedal level fill, top leading cap, and `0.985` tactile squeeze |
| `steer-sweep` | `65ms`, `easeOutCubic` | Flat wheel rotation, gyro steering marker, and desktop steer trace |
| `tach-led-bar` | `65ms` + boot sweep | Sequential 12-LED tachometer response and one-shot Windows `START BRIDGE` boot rev check |
| `gear-shift-pop` | `160–240ms`, `springOut` | Directional drum roll on mobile (`±14px` vertical glide on upshift/downshift) and `1.14 -> 1.0` scale impulse on Windows |
| `icon-morph` | `240ms`, `elasticOut` | Counter-rotated scale overshoot morph on synchronized `Lights` (`HIGH`/`LOW`/`OFF`), Lock, Pause, and `Settings` (`180°` gear spin) |
| `hud-node-glide` | `280–340ms`, `springOut` | Immediate drag (`Duration.zero`), spring-glided reset/swap/slider HUD moves and `300ms` spring wheel center settle |
| `desktop-hero` | `240ms + 18ms/char`, `forever` rings, `320ms` shake | Staggered letter-by-letter device title reveal, pulsing QR/status rings, and `Test Rumble` stage shake |
| `sliding-mode-rail` | `210ms`, `easeOutCubic` | Smooth `AnimatedAlign` thumb glide + cross-scale mode switch (`GYRO \| WHEEL \| BUTTONS`) |
| `button-press` | `65–120ms`, `easeOutCubic` | Tactile `0.95–0.97` scale compression on WPF buttons, steer pads, and deck slots |
| `dialog-enter` | `220ms`, `easeOutCubic` | Combined fade, slide upward, and `0.95 -> 1.0` scale modal entrance (`showMotorsportDialog`) |
| `drawer-slide` | `220ms`, `CubicEase` | Windows `HUD & MINI-MAP CAPTURE` slide-over drawer and backdrop fade |

## Do's and Don'ts

### Do:
- **Do** keep steering, pedals, and telemetry clearly legible without overlap from `568x320` compact phones to `1024x768` tablets and `1180x760` Windows desktops.
- **Do** display muted `N/A` for unavailable gear/speed and `—` for unavailable RPM, slip, or headlights whenever telemetry is unavailable, paused, or stale.
- **Do** neutralize every steering, pedal, and button axis immediately on pause, backgrounding, disconnect, window close, or 250 ms packet timeout.
- **Do** collapse motion durations cleanly when `disableAnimations` is active.

### Don't:
- **Don't** add unbounded looping animations that drain battery, hang automated widget tests, or distract from braking markers.
- **Don't** sacrifice pedal boundary visibility or switch away from full-column red/green touch targets.
- **Don't** block UDP control packet sending behind telemetry parsing or mini-map screen capture.
