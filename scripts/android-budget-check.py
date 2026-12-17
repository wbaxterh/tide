"""D-23: save a different limit, stop the process, then read it and its history.

Run after scripts/android-build.sh debug budget on the test emulator.
Like the gallery test, this resets the example's app data.
"""
from pathlib import Path
import runpy
import subprocess


def main():
    gallery = runpy.run_path(str(Path(__file__).with_name("android-gallery-check.py")))
    adb, tap, seen = (gallery[k] for k in ("adb", "tap", "Seen"))
    package = gallery["PACKAGE"]
    shots = Path("_build/budget-device")
    shots.mkdir(parents=True, exist_ok=True)

    def launch():
        adb("shell", "am", "start", "-W", "-n", f"{package}/.MainActivity")
        gallery["expect"]("title", seen("title").text, "Monthly budget")

    def capture(name):
        (shots / f"{name}.png").write_bytes(subprocess.check_output(["adb", "exec-out", "screencap", "-p"]))

    adb("install", "-r", gallery["APK"])
    adb("shell", "pm", "clear", package)
    launch()
    gallery["expect"]("initial limit", seen("total").text, "$450")
    capture("ocean")
    tap("history")
    seen("back")
    capture("empty")
    tap("back")
    tap("limit")
    adb("shell", "input", "keyevent", "KEYCODE_MOVE_END", "KEYCODE_DEL", "KEYCODE_DEL", "KEYCODE_DEL")
    adb("shell", "input", "text", "725")
    if gallery["keyboard_top"]() is not None:
        adb("shell", "input", "keyevent", "BACK")
    tap("save")
    gallery["expect"]("accepted limit", seen("total").text, "$725")
    adb("shell", "am", "force-stop", package)
    launch()
    gallery["expect"]("restored limit", seen("total").text, "$725")
    tap("plum")
    seen("total")
    capture("plum")
    tap("history")
    gallery["expect"]("restored history", seen("save-0:value").text, "$725")
    capture("history")
    tap("detail-0")
    gallery["expect"]("detail", seen("saved-limit").text, "$725")
    capture("detail")
    adb("shell", "input", "keyevent", "BACK")
    gallery["expect"]("back to history", seen("save-0:value").text, "$725")
    adb("shell", "input", "keyevent", "BACK")
    gallery["expect"]("back to editor", seen("total").text, "$725")
    print("android budget check passed: $725 and history survived force stop")


if __name__ == "__main__":
    main()
