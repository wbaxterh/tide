"""T-02: build and drive a fresh app, without borrowing any existing app's identity."""
from pathlib import Path
import runpy
import signal
import shutil
import subprocess
import sys
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "tide"


def output(*args, cwd=ROOT):
    return subprocess.check_output(args, cwd=cwd, text=True)


def web(name, folder):
    original = (folder / "app.mbt").read_bytes()
    for invalid in (name, "../outside", "bad-name"):
        result = subprocess.run([CLI, "new", invalid], cwd=ROOT, capture_output=True)
        assert result.returncode != 0 and b"Traceback" not in result.stderr, invalid
    assert (folder / "app.mbt").read_bytes() == original
    output("moon", "test", f"examples/{name}")
    output(CLI, "build", "web", cwd=folder)
    site = ROOT / "_build/tide" / name / "web"
    assert f'"dev.tide.app{name}"' in (site / "index.html").read_text(encoding="utf-8")
    screen = output("node", "scripts/preview-drive.mjs", "--site", site, "--tap", "add,add")
    assert f'#title "{name.capitalize()}"' in screen and '#total "2 of 8 glasses"' in screen, screen
    assert b"inspect_model" not in (site / "app.wasm").read_bytes()
    drive_server(name, folder, "--checkWatch", "--watch")
    drive_server("budget", site, "--checkInspector", "--inspect")


def drive_server(name, folder, check, flag):
    with subprocess.Popen([CLI, "run", "web", name, flag, "--port", "0"],
                          cwd=ROOT, stdout=subprocess.PIPE, text=True) as server:
        try:
            for line in server.stdout:
                if line.startswith("http://127.0.0.1:"):
                    subprocess.run(["node", "scripts/preview-drive.mjs", "--site", folder,
                                    "--app", name, check, line.split()[0]], cwd=ROOT, check=True)
                    break
                print(line, end="")
            else:
                raise AssertionError(f"{flag} server failed to start")
        finally:
            server.send_signal(signal.SIGINT)


def android(name):
    gallery = runpy.run_path(str(ROOT / "scripts/android-gallery-check.py"))
    seen = gallery["Seen"]
    assert seen("title").text == name.capitalize()
    assert seen("total").node.get("package") == f"dev.tide.app{name}"
    gallery["tap"]("add")
    assert seen("total").text == "1 of 8 glasses"
    gallery["tap"]("reset")
    assert seen("total").text == "0 of 8 glasses"


def ios(name):
    bundle = f"dev.tide.app{name}"
    container = output("xcrun", "simctl", "get_app_container", "booted", bundle, "data").strip()
    outline = Path(container) / "Documents/tide-outline.txt"
    output("xcrun", "simctl", "launch", "--terminate-running-process", "booted", bundle,
           "-tide.layout", "YES", "-tide.tap", "add")
    for _ in range(40):
        if outline.exists():
            screen = outline.read_text(encoding="utf-8")
            if f'#title "{name.capitalize()}"' in screen and '#total "1 of 8 glasses"' in screen:
                return
        time.sleep(1)
    raise AssertionError("Simulator did not show the generated app after the tap")


def main(target):
    name = "check" + uuid.uuid4().hex[:8]
    folder = ROOT / "examples" / name
    subprocess.run([CLI, "new", name], cwd=ROOT, check=True)
    try:
        if target == "web":
            web(name, folder)
        else:
            subprocess.run([CLI, "run", target, name], cwd=ROOT, check=True)
            {"ios": ios, "android": android}[target](name)
        print(f"ok   T-02 generated, built and drove {name} on {target}")
    finally:
        shutil.rmtree(folder)
        shutil.rmtree(ROOT / "_build/tide" / name, ignore_errors=True)


if __name__ == "__main__":
    main(sys.argv[1])
