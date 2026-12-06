---
version: 1
slug: "mobile-lib-main-dart"
primary_target: "mobile/lib/main.dart"
related_targets: []
---

Scope: Flutter landscape driving surface, Operate mode.
Audience/job: a Forza Horizon 6 player steering with one hand region, operating pedals with the other, and reading live dashboard state.
Proof/content: real controller input, FH6 Data Out RPM/gear/speed, source-labelled indicators, capture-backed mini-map or a labelled position trail.
Chosen direction: Midnight Route, revised to side-by-side steering/dashboard/pedals.
Unresolved: headlight/native indicator capture, physical-device capture performance.

## Direction contract

THESIS: A two-handed driving instrument that refuses the centered-wheel layout and generic remote grid: steering owns one side, pedals the other, live telemetry the center.

OWN-WORLD: Matte asphalt, route green, reflective off-white, amber and critical red; a reflective route trace carries steering, whole regions own pedals, and line form reinforces every color state.

STORY: Pair once, choose gyro/wheel/buttons, drive with live RPM and gear, and lose map or telemetry independently without losing control.

FIRST VIEWPORT: Link and mode above; steering left, RPM/gear/speed and indicators over a faint center mini-map, brake/throttle right, safe custom-action slots below. Unknown values show an em dash, never a fabricated reading.

FORM: Chosen form was fourth of seven grounded candidates; seed:ac6f1d09431c52bc. Code-led composition derives from the assigned landscape sketch, revised for side-by-side controls and live telemetry.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
