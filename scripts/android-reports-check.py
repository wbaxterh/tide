"""P-05: exercise the reports APK against a deterministic local HTTP server."""
from pathlib import Path
import runpy
import subprocess
import sys
import time


def check():
    gallery = runpy.run_path(str(Path(__file__).with_name("android-gallery-check.py")))
    adb, tap, tree = (gallery[k] for k in ("adb", "tap", "tree"))
    shots = Path("_build/reports-device")
    shots.mkdir(parents=True, exist_ok=True)

    def expect(key, label):
        end = time.monotonic() + 30
        while time.monotonic() < end:
            nodes = list(tree().iter("node"))
            for node in nodes:
                if node.get("resource-id") == key and any(n.get("text") == label for n in node.iter("node")):
                    print(key, label, flush=True)
                    (shots / f"{key}.png").write_bytes(subprocess.check_output(["adb", "exec-out", "screencap", "-p"]))
                    return
        raise AssertionError((key, label, [n.get("text") for n in nodes]))

    adb("install", "-r", gallery["APK"])
    adb("reverse", "--no-rebind", "tcp:8765", "tcp:8765")
    try:
        adb("shell", "am", "start", "-S", "-W", "-n", gallery["PACKAGE"] + "/.MainActivity")
        expect("error", "HTTP 503")
        tap("retry")
        expect("empty", "No reports today")
        tap("refresh")
        expect("Seal Beach", "2 to 3 ft")
        for beach in ("Seal Beach", "Huntington Pier", "Newport"):
            photo = gallery["find"]("photo-" + beach)
            assert photo.get("content-desc") == beach + " coastline", photo.attrib
            print("C-06:", photo.get("content-desc"), flush=True)
        tap("refresh")
        expect("loading", "Loading…")
        tap("cancel")
        expect("load", "Load")
        tap("load")
        expect("Huntington Pier", "3 to 4 ft")
    finally:
        adb("reverse", "--remove", "tcp:8765")


if __name__ == "__main__":
    with subprocess.Popen([sys.executable, Path(__file__).with_name("reports-server.py")],
                          stdout=subprocess.PIPE) as server:
        try:
            if not server.stdout.readline():
                raise SystemExit("Reports fixture failed to start")
            if sys.argv[1:] == ["--audit"]:
                adb = runpy.run_path(str(Path(__file__).with_name("android-gallery-check.py")))["adb"]
                adb("reverse", "--no-rebind", "tcp:8765", "tcp:8765")
                try:
                    subprocess.run(["scripts/android-audit.sh", "reports"], check=True)
                finally:
                    adb("reverse", "--remove", "tcp:8765")
            else:
                check()
        finally:
            server.terminate()
