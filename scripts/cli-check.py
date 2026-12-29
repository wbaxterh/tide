"""T-02: build and drive a fresh app, without borrowing any existing app's identity."""
import json
import os
from pathlib import Path
import plistlib
import runpy
import signal
import shutil
import subprocess
import sys
import time
import uuid
import xml.etree.ElementTree as ET
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "tide"
DISPLAY = "Tide & Coast"
PURPOSE = "Attach a photo to a report."


def output(*args, cwd=ROOT):
    return subprocess.check_output(args, cwd=cwd, text=True)


def web(name, folder):
    # G-03: the published API and a freshly scaffolded app must agree.
    skill = (folder / ".agents/skills/tide-app/SKILL.md").read_text(encoding="utf-8")
    agents = (folder / "AGENTS.md").read_text(encoding="utf-8")
    guide = (folder / "llms.txt").read_text(encoding="utf-8")
    assert guide == (ROOT / "website/static/agent/llms.txt").read_text(encoding="utf-8")
    assert guide.startswith(agents) and skill.startswith("---\nname: tide-app\ndescription:")
    assert "Runtime::start(" in skill and "Editor::update(" in skill and "permission(" in skill
    assert guide.endswith(skill.split("---\n", 2)[2].lstrip())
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


def customize(name, folder):
    """T-03: one manifest must override all starter defaults on both platforms."""
    path = folder / "tide.json"
    config = json.loads(path.read_text())
    assert config["id"] == f"dev.tide.app{name}"
    (folder / "icon.png").rename(folder / "coast.png")
    config.update(name=DISPLAY, id=f"org.example.{name}", icon="coast.png", permissions={"camera": PURPOSE})
    path.write_text(json.dumps(config))
    return config


def prebuild(name, folder, config):
    path = folder / "tide.json"
    out = ROOT / "_build/tide" / name
    output(CLI, "prebuild", cwd=folder)
    main = out / "android/app/src/main"
    spec = out / "ios/project.json"
    settings = json.loads(spec.read_text())["targets"]["TideApp"]["settings"]["base"]
    assert settings["PRODUCT_BUNDLE_IDENTIFIER"] == config["id"]
    assert settings["INFOPLIST_KEY_NSCameraUsageDescription"] == PURPOSE
    assert "TIDE_NO_PERMISSIONS" not in spec.read_text()
    assert settings["INFOPLIST_KEY_CFBundleDisplayName"] == DISPLAY
    assert config["id"] in (out / "android/app/build.gradle.kts").read_text()
    manifest = ET.parse(main / "AndroidManifest.xml")
    assert [p.get("{http://schemas.android.com/apk/res/android}name") for p in
            manifest.findall("uses-permission")] == ["android.permission.CAMERA"]
    for icon in (main / "res/drawable-nodpi/tide_icon.png", out / "ios/Assets.xcassets/AppIcon.appiconset/icon.png"):
        assert icon.read_bytes() == (folder / "coast.png").read_bytes()
    original = spec.read_bytes()
    for change in [{"id": "bad id"}, {"icon": "../coast.png"}, {"permissions": {"camera": ""}},
                   {"permissions": {"mystery": True}}, {"icon": "app.mbt"}]:
        path.write_text(json.dumps({**config, **change}))
        result = subprocess.run([CLI, "prebuild", name], cwd=ROOT, capture_output=True)
        assert result.returncode != 0 and b"tide.json" in result.stderr and b"Traceback" not in result.stderr
        assert spec.read_bytes() == original
    path.write_text(json.dumps({**config, "permissions": {}}))
    output(CLI, "prebuild", name)
    assert not ET.parse(main / "AndroidManifest.xml").findall("uses-permission")
    assert "NSCameraUsageDescription" not in spec.read_text()
    assert "TIDE_NO_PERMISSIONS" in spec.read_text()
    privacy = plistlib.loads((out / "ios/PrivacyInfo.xcprivacy").read_bytes())
    assert privacy["NSPrivacyAccessedAPITypes"] == [{
        "NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
        "NSPrivacyAccessedAPITypeReasons": ["CA92.1"],
    }]
    print("ok   T-03 generated both projects, rejected invalid manifests and removed stale permissions")


def android(name):
    gallery = runpy.run_path(str(ROOT / "scripts/android-gallery-check.py"))
    seen = gallery["Seen"]
    assert seen("title").text == name.capitalize()
    assert seen("total").node.get("package") == f"org.example.{name}"
    tools = Path(os.environ.get("ANDROID_HOME") or os.environ["ANDROID_SDK_ROOT"]) / "build-tools"
    aapt = sorted(tools.glob("*/aapt"))[-1]
    apk = ROOT / f"_build/tide/{name}/{name}-debug.apk"
    package = output(aapt, "dump", "badging", apk)
    with ZipFile(apk) as archive:
        libraries = [path for path in archive.namelist() if path.startswith("lib/")]
        abis = {path.split("/")[1] for path in libraries}
        assert abis == {"arm64-v8a", "x86_64"} and all(f"lib/{abi}/libtide.so" in libraries for abi in abis)
    assert f"application-label:'{DISPLAY}'" in package and "application-icon-" in package
    assert "android.permission.CAMERA" in package and "android.permission.INTERNET" not in package
    gallery["tap"]("add")
    assert seen("total").text == "1 of 8 glasses"
    gallery["tap"]("reset")
    assert seen("total").text == "0 of 8 glasses"


def ios_device():
    # simctl's 'booted' can select a different phone from the Tide CLI.
    return runpy.run_path(str(CLI))["simulator"](None)


def ios(name, device):
    bundle = f"org.example.{name}"
    installed = Path(output("xcrun", "simctl", "get_app_container", device, bundle, "app").strip())
    info = plistlib.loads((installed / "Info.plist").read_bytes())
    assert info["CFBundleDisplayName"] == DISPLAY and info["CFBundleIdentifier"] == bundle
    assert info["NSCameraUsageDescription"] == PURPOSE and (installed / "Assets.car").exists()
    container = output("xcrun", "simctl", "get_app_container", device, bundle, "data").strip()
    outline = Path(container) / "Documents/tide-outline.txt"
    output("xcrun", "simctl", "launch", "--terminate-running-process", device, bundle,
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
            prebuild(name, folder, customize(name, folder))
        else:
            customize(name, folder)
            if target == "ios":
                device = ios_device()
                subprocess.run([CLI, "run", target, name, "--device", device], cwd=ROOT, check=True)
                ios(name, device)
            else:
                subprocess.run([CLI, "run", target, name], cwd=ROOT, check=True)
                android(name)
        print(f"ok   T-02 generated, built and drove {name} on {target}")
    finally:
        shutil.rmtree(folder)
        shutil.rmtree(ROOT / "_build/tide" / name, ignore_errors=True)


if __name__ == "__main__":
    main(sys.argv[1])
