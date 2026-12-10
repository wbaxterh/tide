#!/usr/bin/env python3
"""Reads the to-do list, examples/todo, off a running emulator or device.

Its list fills: the screen is fixed and the list is the part that scrolls.
Build it first with `scripts/android-build.sh debug todo`. This adds more
items than the screen is tall and checks that the count above the list and
the button below it never move, that the last item is reached by scrolling
the list, and that a switch in the scrolled list reaches the core.

  scripts/android-todo-check.py [path/to/app.apk]
"""
import importlib.util
import os
import sys
import time

here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("gallery_check", os.path.join(here, "android-gallery-check.py"))
shared = importlib.util.module_from_spec(spec)
spec.loader.exec_module(shared)
adb, tree, bounds, size, expect, step, keyboard_top = (
    shared.adb, shared.tree, shared.bounds, shared.size, shared.expect, shared.step, shared.keyboard_top)

ITEMS = 14


def keyed(key):
    """The bounds and text of the node with this key as it is now, with no scrolling to find it."""
    for node in tree().iter("node"):
        if node.get("resource-id") == key:
            text = next((n.get("text") for n in node.iter("node") if n.get("text")), "")
            return bounds(node), text
    raise SystemExit(f"no node on screen has the key {key}")


def item(title):
    """The bounds of the switch for this item, or None when it is scrolled out of view."""
    for node in tree().iter("node"):
        if node.get("content-desc") == title:
            return bounds(node)
    return None


def tap(box):
    left, top, right, bottom = box
    adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))
    time.sleep(0.5)


def main():
    apk = sys.argv[1] if len(sys.argv) > 1 else shared.APK
    adb("install", "-r", apk)
    adb("shell", "pm", "clear", shared.PACKAGE)
    adb("shell", "cmd", "uimode", "night", "no")
    adb("shell", "am", "start", "-W", "-n", f"{shared.PACKAGE}/.MainActivity")
    for _ in range(30):
        if any(node.get("resource-id") == "count" for node in tree().iter("node")):
            break
        time.sleep(1)
    count, text = keyed("count")
    expect("the count at first", text, "0 left")
    clear, _ = keyed("clear")
    nodes = list(tree().iter("node"))
    floor = min((bounds(n)[1] for n in nodes if n.get("resource-id") == "android:id/navigationBarBackground"), default=size()[1])
    # With an empty list that fills, the button under it is already at the foot of the screen.
    if not floor - 200 < clear[3] <= floor:
        raise SystemExit(f"Clear done is not at the foot of the screen: it ends at {clear[3]}, the screen at {floor}")
    step("with nothing in it, the list fills the screen and Clear done sits at the foot")

    draft, _ = keyed("draft")
    add, _ = keyed("add")
    tap(draft)
    for number in range(1, ITEMS + 1):
        adb("shell", "input", "text", f"Task{number}")
        time.sleep(0.4)
        tap(add)
    expect("the count with the keyboard up", keyed("count"), (count, f"{ITEMS} left"))
    adb("shell", "input", "keyevent", "4")  # back puts the keyboard away
    time.sleep(1)
    if keyboard_top() is not None:
        raise SystemExit("the keyboard did not go away")
    step(f"{ITEMS} items were typed and added, and the count did not move")

    expect("the count's place with a full list", keyed("count")[0], count)
    expect("Clear done's place with a full list", keyed("clear")[0], clear)
    items, _ = keyed("items")
    if not (items[1] >= draft[3] and items[3] <= clear[1]):
        raise SystemExit(f"the list {items} is not between the field {draft} and Clear done {clear}")
    first, last = item("Task1"), item(f"Task{ITEMS}")
    if first is None or first[1] < items[1]:
        raise SystemExit(f"the first item is not at the top of the list: {first} in {items}")
    if last is not None and last[3] <= items[3]:
        raise SystemExit(f"{ITEMS} items fit on the screen, so this check shows nothing: add more")
    step("the list is longer than the room it has, and the screen did not grow: Clear done is where it was")

    middle = (items[0] + items[2]) // 2
    for _ in range(6):
        adb("shell", "input", "swipe", str(middle), str(items[3] - 40), str(middle), str(items[1] + 40), "300")
        time.sleep(0.8)
    last = item(f"Task{ITEMS}")
    if last is None or last[3] > items[3]:
        raise SystemExit(f"the last item was not reached by scrolling the list: {last} in {items}")
    first = item("Task1")
    if first is not None and first[1] >= items[1]:
        raise SystemExit(f"the first item is still whole at the top after scrolling: {first}")
    expect("the count's place after scrolling the list", keyed("count")[0], count)
    expect("Clear done's place after scrolling the list", keyed("clear")[0], clear)
    step("scrolling the list reached the last item, and the count and Clear done stayed where they were")

    tap(last)
    expect("the count after finishing the last item", keyed("count")[1], f"{ITEMS - 1} left")
    tap(clear)
    if item(f"Task{ITEMS}") is not None:
        raise SystemExit("Clear done did not take the finished item out of the list")
    step("a switch in the scrolled list reached the core, and Clear done took the item away")
    print("android to-do check passed")


if __name__ == "__main__":
    main()
