"""T-04: time a real save through two native frames, then read back the retained count."""
from pathlib import Path
import runpy
import shutil
import signal
import subprocess
import sys
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
cli = runpy.run_path(str(ROOT / "scripts/cli-check.py"))
output = cli["output"]
target = sys.argv[1]
device = cli["ios_device"]() if target == "ios" else None
name = "refresh" + uuid.uuid4().hex[:8]
app = ROOT / "examples" / name
bundle = "dev.tide.app" + name


def wait_for(message):
    for line in process.stdout:
        if not line.startswith(("    ", "Compile", "Swift", "Ld ", "Copy")):
            print(line.rstrip(), flush=True)
        if line.strip() == message:
            return
    raise AssertionError("watch stopped before " + message)


def check():
    wait_for("Native frame 0")
    if target == "android":
        gallery = runpy.run_path(str(ROOT / "scripts/android-gallery-check.py"))
        gallery["tap"]("add")
        assert gallery["Seen"]("total").text == "1 of 8 glasses"
    else:
        container = output("xcrun", "simctl", "get_app_container", device, bundle, "data").strip()
        outline = Path(container) / "Documents/tide-outline.txt"
        output("xcrun", "simctl", "launch", "--terminate-running-process", device, bundle,
               "-tide.layout", "YES", "-tide.tap", "add")
        wait_for("Native frame 0")
        expect(outline, "1 of 8 glasses")
    source = app / "app.mbt"
    changed = source.read_text().replace("of 8 glasses", "of 8 cups")
    source.write_text(changed + "\ninvalid moonbit\n")
    wait_for("Watch build failed; keeping previous app.")
    if target == "android":
        gallery["tap"]("add")
        assert gallery["Seen"]("total").text == "2 of 8 glasses"
    start = time.monotonic()
    source.write_text(changed)
    wait_for("Native frame 1")
    elapsed = time.monotonic() - start
    print(f"T-04 {target} save to two native frames: {elapsed * 1000:.0f} ms", flush=True)
    if target == "android":
        assert gallery["Seen"]("total").text == "2 of 8 cups"
        gallery["tap"]("add")
        assert gallery["Seen"]("total").text == "3 of 8 cups"
        (ROOT / "_build/refresh.png").write_bytes(subprocess.check_output(["adb", "exec-out", "screencap", "-p"]))
    else:
        expect(outline, "1 of 8 cups")
    assert elapsed < 2, elapsed


def expect(path, value):
    for _ in range(100):
        if path.exists() and f'#total "{value}"' in path.read_text():
            return
        time.sleep(.1)
    raise AssertionError(value)


def expired(*_):
    raise TimeoutError("native watch did not finish")


signal.signal(signal.SIGALRM, expired)
signal.alarm(600)
output(ROOT / "tide", "new", name)
try:
    command = [ROOT / "tide", "run", target, name, "--watch"]
    if device:
        command.extend(["--device", device])
    with subprocess.Popen(command, cwd=ROOT,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) as process:
        try:
            check()
        finally:
            process.send_signal(signal.SIGINT)
finally:
    shutil.rmtree(app)
    shutil.rmtree(ROOT / "_build/tide" / name, ignore_errors=True)
