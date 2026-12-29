"""P-12: drive the Contacts example installed by ./tide run PLATFORM access."""
from pathlib import Path
import runpy
import subprocess
import sys
import time

BUNDLE = "dev.tide.appaccess"


def android():
    ui = runpy.run_path(str(Path(__file__).with_name("android-gallery-check.py")))
    adb, seen, tap = ui["adb"], ui["Seen"], ui["tap"]
    adb("shell", "pm", "clear", BUNDLE)
    adb("shell", "am", "start", "-W", "-n", BUNDLE + "/com.hubersoftware.sudoku.MainActivity")
    assert seen("status").text == "Not allowed"
    assert seen("request").enabled
    tap("request")
    tap("com.android.permissioncontroller:id/permission_deny_button")
    assert seen("status").text == "Not allowed"
    tap("request")
    tap("com.android.permissioncontroller:id/permission_allow_button")
    assert seen("status").text == "Allowed"
    assert not seen("request").enabled
    tap("check")
    assert seen("status").text == "Allowed"
    assert "android.permission.READ_CONTACTS: granted=true" in adb("shell", "dumpsys", "package", BUNDLE)
    print("ok   P-12 Android denied, requested again, granted and rechecked")


def ios():
    device = runpy.run_path(str(Path(__file__).resolve().parents[1] / "tide"))["simulator"](None)

    def sim(command, *args):
        return subprocess.check_output(["xcrun", "simctl", command, device, *args], text=True).strip()

    outline = Path(sim("get_app_container", BUNDLE, "data")) / "Documents/tide-outline.txt"
    for decision, expected in [("revoke", "Not allowed"), ("grant", "Allowed")]:
        sim("terminate", BUNDLE)
        sim("privacy", decision, "contacts", BUNDLE)
        outline.unlink(missing_ok=True)
        sim("launch", BUNDLE, "-tide.layout", "YES", "-tide.tap", "check")
        for _ in range(40):
            time.sleep(.5)
            if outline.exists() and f'#status "{expected}"' in outline.read_text():
                break
        else:
            raise AssertionError(expected)
    print("ok   P-12 Simulator read revoked and granted Contacts authorization")


{"android": android, "ios": ios}[sys.argv[1]]()
