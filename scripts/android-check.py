#!/usr/bin/env python3
"""Drives the Sudoku APK on a running emulator or device and fails loudly.

It proves, on real Android: the MoonBit library loads, the first screen
draws, a tap reaches the core and its patches are applied, a native stream
starts and stops with the app, a call to a native module survives the
process being killed, and a game played to the end by touch is recorded as
a win that is still there after the process is killed.

  scripts/android-check.py [path/to/app.apk]
"""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

from sudoku_solve import solve

PACKAGE = "com.hubersoftware.sudoku"
APK = "android/app/build/outputs/apk/debug/app-debug.apk"

# How many times another app's "isn't responding" dialog was put away.
STALLS = [0]


def adb(*args):
    result = subprocess.run(["adb", *args], capture_output=True, text=True)
    if result.returncode != 0:
        raise SystemExit(f"adb {' '.join(args)} failed: {result.stderr.strip() or result.stdout.strip()}")
    return result.stdout


def stalled(nodes):
    """Puts away a dialog saying another app is not responding, and says whether there was one.

    On a slow emulator the launcher can stall after the screen is resized, and its dialog
    covers the app. Our own app not responding is a failure, and is left on screen.
    """
    said = next((n.get("text") for n in nodes if (n.get("text") or "").endswith("isn't responding")), None)
    wait = next((n for n in nodes if n.get("text") == "Wait"), None)
    if said is None or wait is None or said.startswith("Sudoku"):
        return False
    left, top, right, bottom = (int(v) for v in re.findall(r"\d+", wait.get("bounds")))
    print(f"note: {said}. Chose Wait and went on.")
    STALLS[0] += 1
    subprocess.run(["adb", "shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2)])
    time.sleep(2)
    return True


def screen():
    """The visible nodes, as uiautomator reports them."""
    for _ in range(5):
        dump = subprocess.run(["adb", "exec-out", "uiautomator", "dump", "/dev/tty"], capture_output=True, text=True).stdout
        start, end = dump.find("<?xml"), dump.rfind("</hierarchy>")
        if start >= 0 and end > start:
            nodes = list(ET.fromstring(dump[start:end + len("</hierarchy>")]).iter("node"))
            if not stalled(nodes):
                return nodes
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
            STALLS[0] += 1
            tap("Wait")  # a freshly booted emulator sometimes stalls its own system UI
            continue
        for text in seen:
            if wanted(text):
                return text
        time.sleep(1)
    crash = adb("logcat", "-d", "-s", "AndroidRuntime:E", "Tide:W")
    # Keep the exception and its first frames as well as the bottom of a long stack.
    if len(crash) > 11000:
        crash = crash[:8000] + "\n... truncated ...\n" + crash[-3000:]
    raise SystemExit(f"not on screen after {seconds}s. Screen shows {seen}\n{crash}")


def tap(label):
    for node in screen():
        if label in (node.get("text"), node.get("content-desc")):
            x, y = center(node)
            adb("shell", "input", "tap", str(x), str(y))
            return
    shown = [node.get("text") or node.get("content-desc") for node in screen()]
    raise SystemExit(f"nothing on screen says {label!r}. Screen shows {[text for text in shown if text]}")


def clock():
    """The game clock on screen, in seconds."""
    minutes, seconds = wait_for(lambda text: re.fullmatch(r"\d+:\d\d", text)).split(":")
    return int(minutes) * 60 + int(seconds)


def center(node):
    x1, y1, x2, y2 = map(int, re.findall(r"\d+", node.get("bounds")))
    return (x1 + x2) // 2, (y1 + y2) // 2


def board():
    """The squares and the digit pad as a screen reader hears them, with where to touch each."""
    cells, squares, pad = [0] * 81, {}, {}
    for node in screen():
        heard = node.get("content-desc") or ""
        square = re.match(r"Row (\d), column (\d), (\d|empty|notes)", heard)
        digit = re.fullmatch(r"(\d), -?\d left", heard)
        if square:
            index = (int(square[1]) - 1) * 9 + int(square[2]) - 1
            cells[index] = int(square[3]) if square[3].isdigit() else 0
            squares[index] = center(node)
        elif digit:
            pad[int(digit[1])] = center(node)
    if len(squares) != 81 or len(pad) != 9:
        raise SystemExit(f"the board is not all on screen: {len(squares)} squares and {len(pad)} pad digits")
    return cells, squares, pad


def win():
    """Plays the game on screen to the end by touch. Returns how many digits it placed."""
    placed = 0
    for _ in range(4):
        cells, squares, pad = board()
        solution = list(cells)
        if not solve(solution):
            raise SystemExit("the board on screen has no solution")
        todo = [index for index in range(81) if cells[index] == 0]
        if not todo:
            return placed
        for index in todo:
            for x, y in (squares[index], pad[solution[index]]):
                adb("shell", "input", "tap", str(x), str(y))
                time.sleep(0.2)
            placed += 1
    raise SystemExit("four passes over the board did not fill it")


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
    # S-09: compare completed boards, not just their different clue counts.
    seen = set()

    def remember():
        cells = board()[0]
        if not solve(cells) or tuple(cells) in seen:
            raise SystemExit("unsolvable or repeated Sudoku deal")
        seen.add(tuple(cells))

    remember()

    # A launcher that stalls just now can take the tap for its own dialog. Only then is Hard
    # tapped again: a tap lost with no dialog in the way would be the app's fault, and fails.
    for attempt in range(3):
        before = STALLS[0]
        tap("Hard")
        try:
            wait_for(lambda text: text == "53 to go", seconds=30 if attempt == 2 else 10)
            break
        except SystemExit:
            if attempt == 2 or STALLS[0] == before:
                raise
            print("note: a stalled launcher was in the way of the tap on Hard. Tapping it again.")
    step("a tap reached the core and its patches were applied: 53 to go")
    remember()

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

    # Spec S-03. A whole game by touch: the win is counted at its level with
    # its time, and the record outlives the process.
    tap("Easy")
    wait_for(lambda text: text == "41 to go")
    wait_for(lambda text: text == "Easy: no wins yet")
    remember()
    placed = win()
    wait_for(lambda text: text == "Solved")
    record = wait_for(lambda text: re.fullmatch(r"Easy: 1 won, best \d+:\d\d", text))
    step(f"{placed} digits placed by touch won the game: {record}")
    adb("shell", "am", "force-stop", PACKAGE)
    launch()
    wait_for(lambda text: text == record)
    tap("New game")
    wait_for(lambda text: text == "41 to go")
    wait_for(lambda text: text == record)
    step("the record came back from storage after a force stop and outlived the game")
    remember()
    step("S-09 four distinct answers across level changes, restart and New")
    print("android check passed")


if __name__ == "__main__":
    main()
