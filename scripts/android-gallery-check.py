#!/usr/bin/env python3
"""Reads the gallery of every component off a running emulator or device.

Build it first with `scripts/android-build.sh debug gallery`. For each
component in examples/gallery this checks what Android shows and says, and
that touching it reaches the core: a list, texts and their spoken words, a button
and its disabled and selected states, a field that is typed into, a toggle,
an image's description and a grid (spec C-02, C-03, C-05, I-03, I-09, V-04).

  scripts/android-gallery-check.py [path/to/app.apk]
"""
import re
from pathlib import Path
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
    subprocess.run(["adb", "shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2)])
    time.sleep(2)
    return True


def tree():
    """The screen as uiautomator reports it: what TalkBack would be given."""
    for _ in range(5):
        dump = subprocess.run(["adb", "exec-out", "uiautomator", "dump", "/dev/tty"], capture_output=True, text=True).stdout
        start, end = dump.find("<?xml"), dump.rfind("</hierarchy>")
        if start >= 0 and end > start:
            root = ET.fromstring(dump[start:end + len("</hierarchy>")])
            if not stalled(list(root.iter("node"))):
                return root
        time.sleep(1)
    raise SystemExit("uiautomator would not dump the screen")


def bounds(node):
    return tuple(map(int, re.findall(r"\d+", node.get("bounds"))))


def size():
    return tuple(map(int, re.search(r"(\d+)x(\d+)\s*$", adb("shell", "wm", "size").strip()).groups()))


def scroll(up):
    width, height = size()
    start, end = (height * 0.3, height * 0.7) if up else (height * 0.7, height * 0.3)
    adb("shell", "input", "swipe", str(width // 2), str(int(start)), str(width // 2), str(int(end)), "400")
    time.sleep(0.8)


def find(key):
    """The node with this key, scrolled to if it is off screen. A key is a resource id."""
    for step in range(9):
        nodes = list(tree().iter("node"))
        # The screen ends where the navigation bar starts. A node cut off there is not one to touch yet.
        floor = min((bounds(n)[1] for n in nodes if n.get("resource-id") == "android:id/navigationBarBackground"), default=size()[1])
        for node in nodes:
            left, top, right, bottom = bounds(node)
            if node.get("resource-id") == key and bottom - top >= 40 and bottom <= floor:
                return node
        scroll(up=step >= 4)
    raise SystemExit(f"no node on screen has the key {key}")


def keyboard_top():
    """Where the keyboard starts, in pixels from the top, or None when it is away."""
    state = adb("shell", "dumpsys", "window", "InputMethod")
    if "isVisible=true" not in state:
        return None
    frame = re.search(r"touchable region=SkRegion\(\((\d+),(\d+),(\d+),(\d+)\)\)", state)
    return int(frame.group(2)) if frame else None


class Seen:
    """What a node and the nodes inside it show and say."""

    def __init__(self, key):
        self.node = find(key)
        inside = list(self.node.iter("node"))
        self.text = next((n.get("text") for n in inside if n.get("text")), "")
        self.says = next((n.get("content-desc") for n in inside if n.get("content-desc")), "")
        self.named = [n.get("text") for n in inside[1:] if n.get("text")]
        self.enabled = all(n.get("enabled") == "true" for n in inside if n.get("clickable") == "true")
        self.checked = any(n.get("checked") == "true" for n in inside)
        self.bounds = bounds(self.node)


def tap(key):
    left, top, right, bottom = Seen(key).bounds
    adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))
    time.sleep(0.6)


def expect(what, got, wanted):
    if got != wanted:
        raise SystemExit(f"{what}: the device has {got!r}, the gallery says {wanted!r}")


def step(what):
    print("ok  ", what)


def main():
    apk = sys.argv[1] if len(sys.argv) > 1 else APK
    adb("install", "-r", apk)
    adb("shell", "pm", "clear", PACKAGE)
    adb("shell", "cmd", "uimode", "night", "no")
    adb("shell", "am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity")
    for _ in range(30):
        if any(node.get("resource-id") == "title" for node in tree().iter("node")):
            break
        time.sleep(1)
    expect("the title", Seen("title").text, "Gallery")

    # Text: what is shown, and the words a screen reader is given in its place.
    for key, text in [("text-plain", "Plain text"), ("text-muted", "Muted text"), ("text-accent", "Accent text"),
                      ("text-danger", "Danger text"), ("text-center", "In the middle"), ("text-end", "At the end")]:
        expect(key, Seen(key).text, text)
    expect("the words for 3/9", Seen("text-spoken").says, "3 of 9")
    step("seven texts are shown, and 3/9 is read as 3 of 9")

    # Button: a tap reaches the core, and disabled is a state the system reports.
    expect("Clear before any tap", Seen("clear").enabled, False)
    tap("clear")
    expect("the count after a tap on a disabled button", Seen("taps").text, "Tapped 0 times")
    tap("count")
    expect("the count after a tap", Seen("taps").text, "Tapped 1 times")
    expect("Clear once there is a count", Seen("clear").enabled, True)
    tap("clear")
    expect("the count after Clear", Seen("taps").text, "Tapped 0 times")
    expect("Clear after clearing", Seen("clear").enabled, False)
    step("a button counts, and Clear is disabled until there is something to clear")

    # Compose reports a selected button as checked.
    expect("One at first", (Seen("pick-One").checked, Seen("pick-Two").checked), (True, False))
    tap("pick-Two")
    expect("after choosing Two", (Seen("pick-One").checked, Seen("pick-Two").checked), (False, True))
    step("the selected one of two buttons moved from One to Two")

    expect("the words for +1", Seen("plus").says, "Add one")
    tap("plus")
    expect("the count after +1", Seen("taps").text, "Tapped 1 times")
    step("a button with spoken words says Add one, and still counts")

    # Field: typing reaches the core as the new value. A disabled field takes none.
    # Its label is a text inside it, which is what names it for a screen reader. Material
    # keeps the placeholder back until the field has the focus, so at rest the label is all.
    empty = Seen("name")
    expect("the empty name field", (empty.named, empty.says), (["Name"], ""))
    tap("name")
    adb("shell", "input", "text", "W")
    # I-07: issue a second input only after the field has moved, without tapping again.
    nodes = {n.get("resource-id"): n for n in tree().iter("node")}
    expect("focus after reordering", nodes["name"].get("focused"), "true")
    if "hello" in nodes and bounds(nodes["hello"])[1] < bounds(nodes["name"])[3]:
        raise SystemExit("the greeting did not move below the field")
    adb("shell", "input", "text", "es")
    time.sleep(1)
    # With the keyboard up, the field being typed in must still be on screen, above the keys.
    keys = keyboard_top()
    if keys is None:
        raise SystemExit("the keyboard did not come up for the name field")
    field = next((bounds(n) for n in tree().iter("node") if n.get("resource-id") == "name"), None)
    if field is None or field[3] > keys or field[1] < 0:
        raise SystemExit(f"the field being typed in is not visible above the keyboard: field {field}, keyboard from {keys}")
    adb("shell", "input", "keyevent", "4")  # back puts the keyboard away
    time.sleep(1)
    if keyboard_top() is not None:
        raise SystemExit("the keyboard did not go away")
    expect("the greeting after typing", Seen("hello").text, "Hello, Wes")
    typed = Seen("name")
    positions = {n.get("resource-id"): bounds(n) for n in tree().iter("node")}
    if positions["name"][3] > positions["hello"][1]:
        raise SystemExit("the filled name field must precede its greeting")
    # The label stays once there is a value, so a field that holds one still has a name.
    expect("the field after typing", (typed.text, typed.named, typed.says), ("Wes", ["Name"], ""))
    off = Seen("name-off")
    # Spoken words ride on the label: they are said in its place, and stay when there is a value.
    expect("the disabled field", (off.text, off.named, off.says, off.enabled), ("Set by the app", ["Status"], "A field that is off", False))
    step("typing Wes reached the core with the field in view above the keyboard; a filled field keeps its name, and the disabled field is reported as disabled")

    # Toggle: a switch reports its new value. A disabled one stays put.
    wifi = Seen("wifi")
    expect("Wi-Fi at first", (wifi.says, wifi.checked, wifi.enabled), ("Wi-Fi", False, True))
    tap("wifi")
    expect("the status after switching", Seen("wifi-status").text, "Wi-Fi is on")
    expect("Wi-Fi after switching", Seen("wifi").checked, True)
    locked = Seen("locked")
    expect("the disabled toggle", (locked.says, locked.checked, locked.enabled), ("Locked on", True, False))
    tap("locked")
    expect("the disabled toggle after a tap", Seen("locked").checked, True)
    expect("the status after a tap on the disabled toggle", Seen("wifi-status").text, "Wi-Fi is on")
    step("a toggle switched Wi-Fi on, and the disabled one did not move")

    expect("the image's description", Seen("wave").text or Seen("wave").says, "A wave")
    step("an image is described as A wave")

    # C-12: both modes expose native progress semantics and a readable label.
    for key, label in (("connecting", "Connecting"), ("download", "Downloading")):
        indicator = Seen(key)
        expect(key, indicator.text, label)
        expect(key + " role", indicator.node.get("class"), "android.widget.ProgressBar")
    Path("_build/gallery-progress.png").write_bytes(
        subprocess.check_output(["adb", "exec-out", "screencap", "-p"]))
    step("the spinner and determinate bar are labeled progress indicators")

    # Grid: four cells, two to a line, each a button.
    cells = [Seen(f"cell-{i}").bounds for i in (1, 2, 3, 4)]
    expect("cells 1 and 2 on one line", cells[0][1], cells[1][1])
    expect("cells 1 and 3 in one column", cells[0][0], cells[2][0])
    # Every edge is rounded to a whole pixel, so two cells may differ by one.
    if abs((cells[0][2] - cells[0][0]) - (cells[3][2] - cells[3][0])) > 1:
        raise SystemExit(f"the grid's cells are not one width: {cells}")
    if not (cells[1][0] > cells[0][2] and cells[2][1] > cells[0][3]):
        raise SystemExit(f"the grid is not two by two: {cells}")
    tap("cell-3")
    expect("the count after a tap in the grid", Seen("taps").text, "Tapped 2 times")
    step("a grid of four is two by two, and a cell counts")

    # List, as it is by default: its rows one under the other, reached by scrolling the screen.
    rows = []
    for number in (1, 2, 3):
        row = Seen(f"row-{number}")
        expect(f"row {number}", row.text, f"Row {number}")
        rows.append(row.bounds)
    rows = [Seen(f"row-{number}").bounds for number in (1, 2, 3)]  # all three, in one position of the screen
    if not (rows[0][3] <= rows[1][1] and rows[1][3] <= rows[2][1] and rows[0][0] == rows[2][0]):
        raise SystemExit(f"the list's rows are not one under the other: {rows}")
    step("a list of three rows is one under the other, at the end of the scrolling screen")

    print("android gallery check passed")


if __name__ == "__main__":
    main()
