#!/usr/bin/env python3
"""Measures the browser preview's Android skin against real Android (spec T-14).

Both sides draw the same screen from the same core, and both report where each
node was laid out, by its path from the root. This compares the two, in dp,
relative to the root node.

  adb shell am start -n com.hubersoftware.sudoku/.MainActivity --ez tide.layout true
  adb shell run-as com.hubersoftware.sudoku cat files/tide-layout.json > device.json
  chrome --headless --dump-dom "<preview>/index.html?bare=android&width=<dp>&bounds" > preview.html
  scripts/fidelity.py device.json preview.html [limit in dp]

Prints the mean and the worst difference and fails if the worst is over the
limit. It measures layout only: colour, glyph shapes and motion are not covered.
"""
import json
import re
import sys


def preview(path):
    page = open(path, encoding="utf-8").read()
    found = re.search(r'<pre id="bounds">(.*?)</pre>', page, re.S)
    if not found:
        raise SystemExit("the preview page printed no bounds: open it with ?bare=android&bounds or ?bare=ios&bounds")
    return json.loads(found.group(1).replace("&quot;", '"').replace("&amp;", "&"))


def main():
    real = json.load(open(sys.argv[1], encoding="utf-8"))
    drawn = preview(sys.argv[2])
    limit = float(sys.argv[3]) if len(sys.argv) > 3 else None
    if set(real) != set(drawn):
        raise SystemExit(f"the device laid out {len(real)} nodes and the preview {len(drawn)}: not the same screen")
    offs = []
    for path, a in real.items():
        b = drawn[path]
        for part, index in (("x", 0), ("y", 1), ("width", 2), ("height", 3)):
            origin = real[""][index] - drawn[""][index] if index < 2 else 0
            offs.append((abs(a[index] - b[index] - origin), path, part))
    offs.sort(reverse=True)
    mean = sum(off for off, _, _ in offs) / len(offs)
    within = sum(1 for off, _, _ in offs if off <= 1) / len(offs)
    print(f"{len(real)} nodes, {len(offs)} measurements")
    print(f"mean difference {mean:.2f} dp, worst {offs[0][0]:.2f} dp, {within:.0%} within 1 dp")
    for off, path, part in offs[:5]:
        print(f"  {off:6.2f} dp  {part} of node {path or '(root)'}")
    if limit is not None and offs[0][0] > limit:
        raise SystemExit(f"over the limit of {limit} dp")


if __name__ == "__main__":
    main()
