---
name: Sim Racing Controller (Classic Motorsport Dark)
description: Dark motorsport landscape mobile controller and synchronized Windows WPF bridge built around deep carbon surfaces, FIA crimson braking/redlines, racing cobalt throttle/telemetry, and crisp fluid instrumentation.
colors:
  carbon: "#111318"
  pit-slate: "#181B22"
  pit-elevated: "#1F242E"
  track-well: "#0A0C10"
  gunmetal: "#2B303C"
  racing-blue: "#2E7CF6"
  racing-blue-deep: "#102447"
  pit-white: "#F5F7FA"
  slate-muted: "#949BA8"
  caution-amber: "#FFB800"
  racing-crimson: "#E10600"
  racing-crimson-deep: "#4A1114"
  stop-crimson: "#B81414"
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
  segment: "1.5px"
  tight: "5px"
  pill: "6px"
  panel: "8px"
spacing:
  xs: "6px"
  sm: "8px"
  md: "10px"
  lg: "14px"
  xl: "22px"
components:
  pedal-throttle:
    backgroundColor: "{colors.racing-blue-deep}"
    fillColor: "{colors.racing-blue}"
    textColor: "{colors.pit-white}"
    rounded: "{rounded.panel}"
    padding: "14px"
  pedal-brake:
    backgroundColor: "{colors.racing-crimson-deep}"
    fillColor: "{colors.racing-crimson}"
    textColor: "{colors.pit-white}"
    rounded: "{rounded.panel}"
    padding: "14px"
  panel-surface:
    backgroundColor: "{colors.pit-slate}"
    textColor: "{colors.pit-white}"
    borderColor: "{colors.gunmetal}"
    rounded: "{rounded.panel}"
    padding: "10px"
  mode-sliding-thumb:
    backgroundColor: "{colors.pit-white}"
    textColor: "{colors.carbon}"
    trackColor: "{colors.track-well}"
    rounded: "{rounded.tight}"
    height: "48px"
  deck-button-active:
    backgroundColor: "{colors.racing-blue}"
    textColor: "{colors.pit-white}"
    rounded: "{rounded.pill}"
    height: "48px"
    padding: "3px 6px"
  bridge-primary-button:
    backgroundColor: "{colors.racing-blue}"
    textColor: "{colors.pit-white}"
    borderColor: "{colors.pit-white}"
    rounded: "{rounded.pill}"
    padding: "9px 20px"
---

# Design System: Sim Racing Controller (Classic Motorsport Dark)

## Overview

**Creative North Star: "Classic Motorsport Dark"**

Sim Racing Controller pairs a landscape mobile driving deck with a matching Windows WPF Xbox 360 companion bridge under a unified **Classic Motorsport Dark** telemetry language. Instead of decorative neons or unstyled desktop forms, both apps share deep Carbon (`#111318`) grounds, Pit Slate (`#181B22`) instrument cards, `1px` Gunmetal (`#2B303C`) borders, FIA Crimson (`#E10600`) braking & redlines, Racing Blue (`#2E7CF6`) throttle & active telemetry, and multi-segment tachometer LED bars.

Every state communicates through explicit text labels, LED pips, border weight, and surface fill together—never color alone—and unknown or stale telemetry renders as muted `N/A` (gear/speed) or an em dash (`—`, RPM/indicators) rather than a fabricated zero or inactive state.

**Key Characteristics:**
- Dark carbon surfaces tailored for glare-free driving beside a PC monitor or TV.
- Unified desktop-to-mobile grammar: `#111318` ground, `#181B22` `8px` cards, `#2B303C` hairlines, `#2E7CF6` throttle/CTA blue, `#E10600` brake/redline crimson.
- Multi-segment tachometer LEDs (14 segments mobile / 12 segments Windows) stepping cleanly through Racing Blue → Pit White → Caution Amber → FIA Crimson.
- Dynamic sculpted whole-column pedals with scale ticks and crisp illuminated level caps, plus fluid damped animations that automatically collapse when system Reduce Motion is active.

## Colors

### Primary & Action Roles
- **Racing Blue (`#2E7CF6`)** over **Deep Cobalt (`#102447`)**: Owns the full-column Throttle pedal fill, swept GT steering degree arc, desktop `START BRIDGE` / `RUNNING` state, live `TELEMETRY LIVE` indicator, and pressed Xbox action tiles.
- **FIA Racing Crimson (`#E10600`)** over **Deep Crimson (`#4A1114`)**: Owns the full-column Brake pedal fill, GT wheel 12-o'clock center stripe, high-RPM shift redline LEDs, and active `SHIFT` badge.
- **Caution Amber (`#FFB800`)**: Reserved strictly for caution/warning states (`SLIP`, offline/waiting telemetry, Race Lock active state, Pause icon, and desktop Private LAN warning).

### Neutral Hierarchy
- **Carbon (`#111318`)**: Root app background and DWM native dark Windows 11 caption.
- **Pit Slate (`#181B22`)**: Primary instrument panels (`SteeringPanel`, `DashboardPanel`, desktop setup and telemetry cards).
- **Pit Elevated (`#1F242E`)**: Tactile resting buttons, deck tiles, and interactive desktop pills.
- **Track Well (`#0A0C10`)**: Sunken segmented mode track, LED tachometer housing, desktop inputs, and collapsible `LOG` drawer.
- **Gunmetal (`#2B303C`)**: Crisp `1px` resting frame borders across mobile and Windows desktop.
- **Pit White (`#F5F7FA`)**: High-contrast Gear/Speed numerals, steering wheel rim, sliding mode thumb, and pressed focus borders.
- **Slate Muted (`#949BA8`)**: Secondary field labels, unit captions, unavailable `—` indicator ink.
- **Stop Crimson (`#B81414`)**: Active `STOP BRIDGE` CTA when the virtual Xbox 360 driver is running.

### Named Rules
**The Truthful State Rule.** Color never stands alone and unknown telemetry never wears an active or off state. Unknown indicators print `—` with a muted LED pip (unknown gear/speed print smaller muted `N/A`); live inactive indicators brighten their outline; active warnings fill unambiguously with Crimson, Amber, or Blue.

**The Whole-Region Pedal Rule.** Brake and throttle own full vertical columns in deep Crimson and Cobalt resting bases flooded dynamically upward to `#E10600` and `#2E7CF6` so peripheral vision distinguishes them instantaneously.

## Typography

**Display & UI Font:** `Roboto` (Android/iOS) / `Segoe UI` (Windows desktop)
**Monospace Data Font:** `Consolas` (Windows collapsible `LOG` drawer)

### Hierarchy
- **Display** (`900` weight, `64px`, `0.9` line-height): Active Gear numeral inside mobile `DashboardPanel` and Windows `FORZA HORIZON 6 · DATA OUT` card, paired with a slim `28px` Racing Blue / Crimson underline.
- **Headline** (`800` weight, `30–34px`): Digital speedometer (`km/h`) in both mobile and desktop readouts.
- **Title** (`800–900` weight, `15–22px`): Pedal headings (`BRAKE`, `THROTTLE`), wheel steer percentage (`22px`), and Windows `SIM RACING BRIDGE` header (`15px`).
- **Body** (`600–700` weight, `12–14px`): Desktop inputs (`14px`), RPM telemetry counter (`12px` tabular), and settings controls.
- **Label** (`800–900` weight, `8–10px`, `0.06–0.12em` letter-spacing, uppercase): Sliding mode tabs, indicator LED chips, and deck button captions.

## Layout & Elevation

Zero decorative neon drop shadows, zero frosted blur clutter—visual hierarchy is built cleanly from stepped luminance wells (`#0A0C10` sunken < `#111318` canvas < `#181B22` instrument cards < `#1F242E` raised tiles) and `1px–2.5px` stroke shifts on focus or pointer hold.

- **Mobile Landscape Cockpit:** Slim `42–48px` top bar (`Link`, `Settings`, `Race Lock`, `PAUSE`, connection status, sliding `GYRO | WHEEL | BUTTONS` track), 3-column swappable main deck (`31%` Steering / `38%` Telemetry / `31%` Pedals), and `42–48px` bottom customizable Xbox action strip.
- **Windows Bridge (`820x590`, min `740x540`):** Matching wheel emblem header + `IP ... · COPY` chip + `HUD CAPTURE` toggle, compact connection strip, twin live FH6 & Xbox 360 instrument cards, `220ms` slide-over capture drawer, and collapsible `LOG ▾` drawer.

## Shapes & Motion

- **Panels, Pedals & Cards:** `8px` corners (`6px` interactive pills/buttons/inputs, `5px` sliding mode thumb, `1.5px` tachometer LED segments).
- **Motion System (`DriveMotion` & WPF `Storyboards`):** Honors OS Reduce Motion (`MediaQuery.disableAnimationsOf`) automatically.

| Token | Duration & Curve | Purpose |
|---|---|---|
| `pedal-fill` | `48–75ms`, `easeOutCubic` | Dynamic pedal level fill, top leading cap, and `0.985` tactile squeeze |
| `steer-sweep` | `65ms`, `easeOutCubic` | GT wheel rotation, swept Racing Blue degree arc, and desktop steer trace |
| `tach-led-bar` | `65ms` + boot sweep | Sequential 14/12-LED tachometer response and one-shot Windows `START BRIDGE` boot rev check |
| `gear-shift-pop` | `160–180ms`, `easeOutCubic` | Crisp `1.10 -> 1.0` scale impulse on live Gear transitions |
| `sliding-mode-rail` | `210ms`, `easeOutCubic` | Smooth `AnimatedAlign` thumb glide + cross-scale mode switch (`GYRO \| WHEEL \| BUTTONS`) |
| `button-press` | `65–120ms`, `easeOutCubic` | Tactile `0.95–0.97` scale compression on WPF buttons, steer pads, and deck slots |
| `dialog-enter` | `220ms`, `easeOutCubic` | Combined fade, slide upward, and `0.95 -> 1.0` scale modal entrance (`showMotorsportDialog`) |
| `drawer-slide` | `220ms`, `CubicEase` | Windows `HUD & MINI-MAP CAPTURE` slide-over drawer and backdrop fade |

## Do's and Don'ts

### Do:
- **Do** keep steering, pedals, and telemetry clearly legible from `568x320` phones to `1024x768` tablets and `820x590` Windows desktops.
- **Do** display muted `N/A` for unavailable gear/speed and `—` for unavailable RPM, slip, or headlights whenever telemetry is unavailable, paused, or stale.
- **Do** neutralize every steering, pedal, and button axis immediately on pause, backgrounding, disconnect, window close, or 250 ms packet timeout.
- **Do** collapse motion durations cleanly when `disableAnimations` is active.

### Don't:
- **Don't** add unbounded looping animations that drain battery, hang automated widget tests, or distract from braking markers.
- **Don't** sacrifice pedal boundary visibility or switch away from full-column red/blue touch targets.
- **Don't** block UDP control packet sending behind telemetry parsing or mini-map screen capture.
