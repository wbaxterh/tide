#!/usr/bin/env python3
"""Drives the Sudoku APK on a running emulator or device and fails loudly.

It proves, on real Android: the MoonBit library loads, the first screen
draws, a tap reaches the core and its patches are applied, and a call to a
native module survives the process being killed.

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


def launch():
    adb("shell", "am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity")


def step(what):
    print("ok  ", what, flush=True)


def main():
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
