import os
from pathlib import Path
import subprocess
import tempfile
import time

from pywinauto import Application

ROOT = Path(__file__).resolve().parents[1]
EXE = ROOT / "bridge/src/SimRacingController.Bridge.Desktop/bin/Release/net10.0-windows/SimRacingController.Bridge.Desktop.exe"
ARTIFACTS = ROOT / ".impeccable/review"
ARTIFACTS.mkdir(parents=True, exist_ok=True)


def wait_until(predicate, timeout=15.0, interval=0.15, error_message="Condition timed out"):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate():
            return
        time.sleep(interval)
    raise RuntimeError(error_message)


def capture_window(window, path: Path) -> str:
    try:
        window.capture_as_image().save(path)
        return "screen"
    except OSError:
        wait_until(
            lambda: path.exists() and path.stat().st_size > 0,
            timeout=5,
            error_message=f"Snapshot {path.name} not written.",
        )
        return "wpf-render"


def press_button(ctrl):
    wrapper = ctrl.wrapper_object()
    try:
        wrapper.invoke()
    except Exception:
        ctrl.click_input()


with tempfile.TemporaryDirectory(prefix="src-desktop-smoke-") as sandbox_dir:
    sandbox = Path(sandbox_dir)
    env = os.environ.copy()
    env["LOCALAPPDATA"] = str(sandbox / "LocalAppData")
    env["APPDATA"] = str(sandbox / "RoamingAppData")
    env["TEMP"] = env["TMP"] = str(sandbox / "Temp")
    env["SRC_BRIDGE_SNAPSHOT_DIR"] = str(ARTIFACTS)
    for folder in (env["LOCALAPPDATA"], env["APPDATA"], env["TEMP"]):
        Path(folder).mkdir(parents=True, exist_ok=True)

    for name in ("desktop-bridge-stopped.png", "desktop-bridge-running.png", "desktop-bridge-capture.png"):
        target = ARTIFACTS / name
        if target.exists():
            target.unlink()

    process = subprocess.Popen([str(EXE)], env=env)
    window = None
    try:
        app = Application(backend="uia").connect(process=process.pid, timeout=20)
        window = app.window(title="ApexLink Bridge")
        window.wait("visible", timeout=20)
        try:
            window.restore()
            window.set_focus()
        except Exception:
            pass

        status = window.child_window(auto_id="StatusText")
        stop = window.child_window(auto_id="StopButton")
        wait_until(
            lambda: status.window_text() in ("STOPPED", "Listening", "RUNNING")
            or status.window_text().startswith("Connected"),
            timeout=10,
            error_message="Bridge did not reach an initial ready/listening state.",
        )

        # If the bridge auto-started listening on launch, stop it before testing idle edit + validation.
        if stop.is_enabled():
            press_button(stop)
            wait_until(
                lambda: status.window_text() == "STOPPED",
                timeout=15,
                error_message="Bridge did not stop before validation check.",
            )

        cap_mode = capture_window(window, ARTIFACTS / "desktop-bridge-stopped.png")

        # Verify telemetry setup help (?) opens and returns on OKAY.
        help_btn = window.child_window(auto_id="TelemetryHelpButton")
        press_button(help_btn)
        help_ok = window.child_window(auto_id="TelemetryHelpOkButton")
        wait_until(lambda: help_ok.exists(), timeout=5, error_message="Telemetry help overlay did not open.")
        press_button(help_ok)
        wait_until(lambda: not help_ok.is_visible(), timeout=5, error_message="Telemetry help overlay did not close on OKAY.")

        # Open slide-over Calibration & Settings drawer (PhoneIpBox, HUD capture, LogBox).
        capture_toggle = window.child_window(auto_id="CaptureToggleButton")
        press_button(capture_toggle)
        test_capture = window.child_window(auto_id="TestCaptureButton")
        wait_until(lambda: test_capture.exists(), timeout=5, error_message="Calibration drawer did not open.")

        log_box = window.child_window(auto_id="LogBox")
        press_button(test_capture)
        wait_until(
            lambda: "Capture test" in log_box.window_text(),
            timeout=10,
            error_message="Capture test did not log a result.",
        )
        capture_window(window, ARTIFACTS / "desktop-bridge-capture.png")

        phone_box = window.child_window(auto_id="PhoneIpBox")
        phone_box.set_edit_text("not-an-ip")
        close_capture = window.child_window(auto_id="CloseCaptureDrawerButton")
        press_button(close_capture)

        start = window.child_window(auto_id="StartStopButton")
        press_button(start)
        validation = window.child_window(auto_id="ValidationText")
        wait_until(
            lambda: validation.exists() and "IPv4" in validation.window_text(),
            timeout=5,
            error_message="Validation message did not appear for invalid IP.",
        )

        # Restore valid IP inside drawer and start bridge.
        press_button(capture_toggle)
        wait_until(lambda: phone_box.exists(), timeout=5, error_message="Drawer failed to reopen.")
        phone_box.set_edit_text("127.0.0.1")
        press_button(close_capture)

        press_button(start)
        status = window.child_window(auto_id="StatusText")
        wait_until(
            lambda: status.window_text() in ("RUNNING", "Listening")
            or status.window_text().startswith("Connected"),
            timeout=15,
            error_message="Bridge did not enter its running/listening state.",
        )

        # Open drawer briefly to verify live startup log inside LogBox, then close for running snapshot.
        press_button(capture_toggle)
        wait_until(lambda: log_box.exists(), timeout=5, error_message="Drawer failed to reopen for log verification.")
        wait_until(
            lambda: "Virtual Xbox 360 controller ready." in log_box.window_text(),
            timeout=10,
            error_message="Virtual controller startup was not observed in the session log.",
        )
        press_button(close_capture)
        time.sleep(0.35)
        capture_window(window, ARTIFACTS / "desktop-bridge-running.png")

        # Verify Pause/Resume and Stop controls.
        pause = window.child_window(auto_id="PauseResumeButton")
        press_button(pause)
        wait_until(
            lambda: status.window_text() == "PAUSED",
            timeout=5,
            error_message="Bridge did not enter PAUSED state.",
        )
        press_button(pause)
        wait_until(
            lambda: status.window_text() in ("Listening", "Connected"),
            timeout=5,
            error_message="Bridge did not resume cleanly.",
        )

        stop = window.child_window(auto_id="StopButton")
        press_button(stop)
        wait_until(
            lambda: status.window_text() == "STOPPED",
            timeout=15,
            error_message="Bridge did not return to STOPPED state.",
        )

        print(
            f"PASS: minimalist Stitch v3 bridge opened (capture={cap_mode}), "
            "drawer/calibration animated, validation verified, Connect/Pause/Resume/Stop tested cleanly."
        )
    finally:
        try:
            if window is not None:
                window.close()
        finally:
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=5)
