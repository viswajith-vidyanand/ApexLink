# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Stack

Flutter for the Android and iPhone controller app. A Windows companion/bridge is required for Forza input; its implementation stack is not yet decided.

## Users

The primary user is the project owner: a Forza player on a Windows laptop who wants a more engaging racing-wheel experience using a phone they already own.

## Product Purpose

Turn a phone into a usable, enjoyable Forza racing controller and dashboard. Success means the player can connect the phone to the laptop, steer and operate essential driving controls, see live vehicle information such as RPM and gear, and understand connection/control state without repeatedly looking away from the game.

## Positioning

A phone-first racing controller built specifically around landscape driving, with steering controls on one side and pedals on the other. It combines gyro, touch-wheel, and digital-button steering with real Forza telemetry and an optional faded mini-map rather than acting as a generic remote-control button grid.

## Operating Context

The phone is held horizontally during play and communicates with Forza on a Windows laptop over the local network. The player needs a short setup flow before racing and immediate, glanceable feedback while driving.

## Capabilities and Constraints

- Support Android and iPhone with one Flutter app.
- Target Forza Horizon 6 first; leave room for game-specific control and telemetry adapters later.
- Support three switchable steering modes: physical gyro/tilt, draggable on-screen wheel, and digital left/right buttons.
- Keep steering controls on one side of the landscape screen and throttle/brake on the other; support swapping sides.
- Provide analog steering, throttle, and brake suitable for Forza; button steering is intentionally digital and less precise.
- Display live Forza Horizon 6 Data Out telemetry, prioritizing RPM, gear, speed, and available/derived indicators. Unknown or stale values must never be presented as active or off.
- Investigate headlight and additional dashboard-indicator state through calibrated HUD capture because the FH6 Data Out packet does not expose them directly.
- Provide a faded background mini-map using cropped game capture, with a clearly labeled position-trail fallback drawn from telemetry coordinates.
- Prioritize control traffic over telemetry and map imagery so display features cannot make steering unresponsive.
- Provide a customizable full control deck for Horizon actions rather than fixing the player into a minimal button set.
- Require a Windows companion/bridge that converts phone input into game-controller input and receives FH6 Data Out telemetry.
- Treat low input latency, reliable reconnection, accidental-touch prevention, and safe sensor permission handling as product requirements.
- Prove a thin end-to-end slice first: real steering/pedal input reaching Forza plus live RPM and gear returning from Forza, inside the chosen UI direction, before expanding the full customizable deck and map capture.
- The transport protocol, virtual-controller technology, and Windows bridge stack remain open decisions.
- UI is the first design priority; no existing implementation or visual system must be preserved.

## Evidence on Hand

No product assets, gameplay captures, performance measurements, or user research are present. The repository currently contains no application code; only product records and direction sketches exist.

The official [Forza Horizon 6 Data Out documentation](https://support.forza.net/hc/en-us/articles/51744149102611-Forza-Horizon-6-Data-Out-Documentation) confirms a 324-byte UDP packet sent at the game's frame rate while actively driving. It includes RPM, gear, speed, world position, vehicle dynamics, and player inputs. It does not include a rendered road map, headlight state, or every dashboard indicator. Data stops during menus, pauses, replays, rewinds, and after races, so freshness and unavailable states are required.

## Product Principles

- Steering responsiveness takes priority over telemetry and decorative effects.
- The player should be able to operate core controls by touch and muscle memory.
- Connection, telemetry freshness, and indicator availability must always be unambiguous.
- Setup should be short on every launch after the first successful pairing.
- Steering modes should share a consistent side-by-side layout so switching does not require relearning the interface.
- Telemetry and map failures must degrade the dashboard without disabling the controller.
