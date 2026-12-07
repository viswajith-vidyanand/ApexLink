---
version: 1
slug: "mobile-lib-main-dart"
primary_target: "mobile/lib/main.dart"
related_targets: []
---

Scope: Flutter landscape driving surface and matching Windows WPF Companion Bridge, Operate mode.
Audience/job: a Forza Horizon 6 player steering with one hand region, operating pedals with the other, and reading live dashboard telemetry while pairing cleanly with Windows.
Proof/content: real Xbox 360 controller input, FH6 Data Out RPM/gear/speed, source-labelled indicators, capture-backed mini-map or labelled position trail.
Chosen direction: AMOLED Motorsport — the user's Stitch redesign (`stitch_apexlink_amoled_controller_redesign`) applied across mobile and desktop: pure-black grounds, warm neutral surfaces, signal-green throttle, signal-red brake, amber caution, pill controls, and a flat 12-segment LED shift bar.
Unresolved: physical-device capture performance, target FH6 gear enumeration check.

## Direction contract

THESIS: A two-handed motorsport instrument that preserves zero-lookup side-by-side steering/dashboard/pedals and unified desktop bridge pairing, rejecting toy-like remote grids in favor of flat AMOLED instrumentation and tactile analog motion.

OWN-WORLD: Pure-black AMOLED ground (#000000), surface-low panels (#0C0B0C), sunken wells (#000000), outline-variant hairlines (#2B2628), warm white ink (#F3EFEF), Brake Red brake & redline (#FF3B4E), Throttle Green throttle & steer telemetry (#1CE88A), and Caution Amber warnings (#FFB800). A 12-segment pill LED tachometer, flat dashed-ring wheel, pill mode rail, and damped physical motion unite mobile and desktop.

STORY: Pair once (QR or typed session), pick gyro/wheel/buttons, drive with fluid tachometer LEDs, live gear shifts, fused gyro steering, and lose map or telemetry independently without losing control.

FIRST VIEWPORT: Link, settings, race-lock, and pause top-left in a surface card; pill GYRO/WHEEL/BUTTONS selector top-right; flat touch wheel left, 12-segment LED tach + monumental Gear/km/h center over mini-map/trail, whole-column red Brake and green Throttle wells right, tactile Xbox action deck below. Unknown values show N/A or an em dash, never a fabricated reading.

FORM: User-supplied Stitch AMOLED redesign executed at full fidelity across Flutter mobile and .NET WPF desktop surfaces, replacing the previous Classic Motorsport Dark world.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
