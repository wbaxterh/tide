#!/usr/bin/env python3
"""Drives the Sudoku APK on a running emulator or device and fails loudly.

It proves, on real Android: the MoonBit library loads, the first screen
draws, a tap reaches the core and its patches are applied, a native stream
starts and stops with the app, and a call to a native module survives the
process being killed.

  scripts/android-check.py [path/to/app.apk]
"""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

PACKAGE = "com.hubersoftware.sudoku"
APK = "android/app/build/outputs/apk/debug/app-debug.apk"


def adb(*args):
    result = subprocess.run(["adb", *args], capture_output=True, text=True)
    if result.returncode != 0:
        raise SystemExit(f"adb {' '.join(args)} failed: {result.stderr.strip() or result.stdout.strip()}")
    return result.stdout


def screen():
    """The visible nodes, as uiautomator reports them."""
    for _ in range(5):
        dump = subprocess.run(["adb", "exec-out", "uiautomator", "dump", "/dev/tty"], capture_output=True, text=True).stdout
        start, end = dump.find("<?xml"), dump.rfind("</hierarchy>")
        if start >= 0 and end > start:
            return list(ET.fromstring(dump[start:end + len("</hierarchy>")]).iter("node"))
        time.sleep(1)
    raise SystemExit("uiautomator would not dump the screen")


def texts():
    return [node.get("text") for node in screen() if node.get("text")]


def wait_for(wanted, seconds=30):
    """Waits until some node's text satisfies `wanted`, then returns that text."""
    seen = []
    deadline = time.time() + seconds
    while time.time() < deadline:
        seen = texts()
        if "Wait" in seen and any("responding" in text for text in seen):
            tap("Wait")  # a freshly booted emulator sometimes stalls its own system UI
            continue
        for text in seen:
            if wanted(text):
                return text
        time.sleep(1)
    crash = adb("logcat", "-d", "-s", "AndroidRuntime:E", "Tide:W")
    raise SystemExit(f"not on screen after {seconds}s. Screen shows {seen}\n{crash[-3000:]}")


def tap(label):
    for node in screen():
        if node.get("text") == label:
            x1, y1, x2, y2 = map(int, re.findall(r"\d+", node.get("bounds")))
            adb("shell", "input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2))
            return
    raise SystemExit(f"nothing on screen says {label!r}")


def clock():
    """The game clock on screen, in seconds."""
    minutes, seconds = wait_for(lambda text: re.fullmatch(r"\d+:\d\d", text)).split(":")
    return int(minutes) * 60 + int(seconds)


def launch():
    adb("shell", "am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity")


def step(what):
    print("ok  ", what, flush=True)


def main():
    try:
        check()
    finally:
        subprocess.run(["adb", "shell", "cmd", "uimode", "night", "no"], capture_output=True)


def check():
    apk = sys.argv[1] if len(sys.argv) > 1 else APK
    adb("install", "-r", apk)
    adb("shell", "pm", "clear", PACKAGE)
    adb("logcat", "-c")

    launch()
    wait_for(lambda text: text == "Sudoku")
    easy = wait_for(lambda text: text.endswith("to go"))
    if easy != "41 to go":
        raise SystemExit(f"an Easy game should start with 41 to go, not {easy!r}")
    step("first screen drawn from the core: " + easy)

    tap("Hard")
    wait_for(lambda text: text == "53 to go")
    step("a tap reached the core and its patches were applied: 53 to go")

    # Android destroys and recreates the activity on a theme change. The game,
    # its streams and its modules belong to the process and must carry on.
    adb("shell", "cmd", "uimode", "night", "yes")
    time.sleep(3)
    wait_for(lambda text: text == "53 to go")
    step("the screen survived the activity being recreated")

    first = clock()
    time.sleep(4)
    running = clock()
    if running > first + 12:
        raise SystemExit(f"the clock is running fast, as if two timers were live: {first}s then {running}s")
    if running < first + 2:
        raise SystemExit(f"the clock should tick: {first}s then {running}s four seconds later")
    step(f"a native timer streams into the core: {first}s then {running}s")

    read_at = time.time()
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    left = time.time() + 20
    while "Sudoku" in texts():
        if time.time() > left:
            raise SystemExit("the HOME key did not send the app to the background, so the pause cannot be checked")
        time.sleep(1)
    focus = adb("shell", "dumpsys", "activity", "activities")
    if "mResumedActivity" in focus and PACKAGE in focus.split("mResumedActivity", 1)[1].splitlines()[0]:
        raise SystemExit("the app is off screen but Android still reports it resumed")
    time.sleep(8)
    launch()
    resumed = clock()
    away = time.time() - read_at
    if resumed - running > away - 5:
        raise SystemExit(f"the clock should stop in the background: it gained {resumed - running}s in {away:.0f}s, 8 of them away")
    step(f"the timer stopped in the background: it gained {resumed - running}s in {away:.0f}s, 8 of them away")

    adb("shell", "am", "force-stop", PACKAGE)
    launch()
    wait_for(lambda text: text == "53 to go")
    step("the game came back from storage after a force stop")

    refused = adb("logcat", "-d", "-s", "Tide:W").count("refused")
    if refused:
        raise SystemExit(f"the core refused {refused} message(s)")
    print("android check passed")


if __name__ == "__main__":
    main()
