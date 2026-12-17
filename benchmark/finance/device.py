"""V-01: Android smoke test for the initial and upgraded finance apps."""
import argparse
from pathlib import Path
import re
import subprocess
import time
import xml.etree.ElementTree as ET


def adb(*args):
    return subprocess.check_output(["adb", "-s", "emulator-5554", *args], timeout=45)


def screen():
    xml = adb("exec-out", "uiautomator", "dump", "/dev/tty")
    if b"</hierarchy>" not in xml:
        return {}
    nodes = ET.fromstring(xml[xml.index(b"<?xml"):xml.index(b"</hierarchy>") + 12])
    return {node.get("resource-id"): node for node in nodes.iter("node")
            if node.get("resource-id")}


def find(key, scroll=False):
    for attempt in range(6):
        nodes = screen()
        if key in nodes:
            return nodes[key]
        if scroll and attempt > 0:
            adb("shell", "input", "swipe", "440", "1690", "440", "610", "420")
    raise RuntimeError(f"Missing {key}: {list(nodes)}")


def tap(key):
    node = find(key, scroll=True)
    x, y, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
    adb("shell", "input", "tap", str((x + right) // 2), str((y + bottom) // 2))
    time.sleep(.5)


def expect(key, value):
    node = find(key, scroll=True)
    actual = [n.get("text") for n in node.iter("node")]
    if value not in actual:
        raise RuntimeError(f"{key} expected {value}, saw {actual}")
    print(key, value, flush=True)


VISUAL = ("design", "pages", "layouts", "edits", "lean", "slim", "collections", "editor")


def collection_check(stage):
    """Exercise the disposable Tide collections ledger after the smoke check."""
    package = f"com.hubersoftware.{stage}bench"

    def restart():
        adb("shell", "am", "force-stop", package)
        adb("shell", "am", "start", "-W", "-n",
            package + "/com.hubersoftware.sudoku.MainActivity")
        expect("row:Lunch", "Lunch | food | 725")

    def append(key, value):
        tap(key)
        adb("shell", "input", "keyevent", "KEYCODE_MOVE_END")
        adb("shell", "input", "text", value)
        if b"mInputShown=true" in adb("shell", "dumpsys", "input_method"):
            adb("shell", "input", "keyevent", "BACK")
        find("save", scroll=True)

    def absent(title):
        nodes = screen()
        if "new" not in nodes or "row:" + title in nodes:
            raise AssertionError(f"Expected a ledger without {title}")

    restart()
    tap("new")
    append("title", "Bus")
    append("amount", "125")
    tap("travel")
    tap("save")
    expect("row:Bus", "Bus | travel | 125")
    tap("travel")
    expect("row:Bus", "Bus | travel | 125")
    absent("Lunch")
    tap("edit:Bus")
    append("title", "Pass")
    tap("save")
    expect("row:BusPass", "BusPass | travel | 125")
    absent("Bus")
    restart()
    expect("row:BusPass", "BusPass | travel | 125")
    tap("delete:BusPass")
    expect("row:Lunch", "Lunch | food | 725")
    absent("BusPass")
    restart()
    absent("BusPass")
    tap("summary")
    expect("balance", "-725")
    print("Collection filter, rename, delete and restart passed")


def run(arm, stage, out):
    out.mkdir(parents=True, exist_ok=True)
    visual = stage in VISUAL

    def shot(label):
        (out / f"{arm}-{stage}-{label}.png").write_bytes(adb("exec-out", "screencap", "-p"))

    if arm == "tide":
        package = f"com.hubersoftware.{stage if visual else 'finance'}bench"
        adb("shell", "am", "force-stop", package)
        adb("shell", "am", "start", "-W", "-n",
            package + "/com.hubersoftware.sudoku.MainActivity")
    else:
        adb("reverse", "tcp:8097", "tcp:8097")
        adb("shell", "am", "force-stop", "host.exp.exponent")
        # The launcher can exit before the previous ExperienceActivity is gone.
        time.sleep(2)
        adb("shell", "am", "start", "-W", "-a", "android.intent.action.VIEW",
            "-d", "exp://127.0.0.1:8097", "host.exp.exponent")
    try:
        find("new")
        if (stage == "seed" or visual) and "row:Lunch" not in screen():
            if visual:
                shot("empty")
            tap("new")
            if visual:
                tap("save")
                expect("error", "Invalid")
                shot("invalid")
            for key, value in [("title", "Lunch"), ("amount", "725")]:
                tap(key)
                adb("shell", "input", "text", value)
                time.sleep(.6)
                if b"mInputShown=true" in adb("shell", "dumpsys", "input_method"):
                    adb("shell", "input", "keyevent", "4")
                    # Back returns before the keyboard's exit animation finishes.
                    find("save", scroll=True)
                    time.sleep(.5)
            shot("form")
            tap("save")
        expect("row:Lunch", "Lunch | food | 725")
        shot("ledger")
        tap("summary")
        expect("balance", "-725")
        shot("summary")
        if visual:
            tap("breakdown")
            expect("foodTotal", "725")
            expect("travelTotal", "0")
            shot("breakdown")
        if stage == "final":
            expect("count", "1")
            tap("compare")
            expect("totalNet", "-725")
            shot("compare")
    except Exception:
        shot("failure")
        raise


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("arm", choices=["tide", "expo"])
    parser.add_argument("stage", choices=["seed", "final", *VISUAL])
    parser.add_argument("out", type=Path)
    parser.add_argument("--crud", action="store_true", help="Also edit the disposable Tide collections ledger")
    args = parser.parse_args()
    if args.crud and (args.arm != "tide" or args.stage not in ("collections", "editor")):
        parser.error("--crud requires tide collections or tide editor")
    run(args.arm, args.stage, args.out)
    if args.crud:
        collection_check(args.stage)
