"""T-06: archive a generated iPhone project. Only the CI test omits signing."""
import os
import plistlib
import re
import subprocess
import sys


def signing():
    options = {}
    for name, pattern, example in [
        ("team", r"[A-Z0-9]{10}", "your 10-character Apple team ID"),
        ("version", r"[0-9]+\.[0-9]+\.[0-9]+", "1.0.0"),
        ("build", r"[1-9][0-9]{0,3}", "1"),
    ]:
        key = "TIDE_IOS_" + name.upper()
        value = os.environ.get(key, "")
        if not re.fullmatch(pattern, value):
            sys.exit(f"tide: set {key} to {example}")
        options[name] = value
    return options


def archive(out, name, config, *, team, version, build):
    suffix = "" if team else "-unsigned"
    path = out / f"{name}-{version}-{build}{suffix}.xcarchive"
    if path.exists():
        sys.exit(f"tide: archive already exists: {path}. Increment the build or move it first.")
    flags = (["-allowProvisioningUpdates", "CODE_SIGN_STYLE=Automatic", f"DEVELOPMENT_TEAM={team}"]
             if team else ["CODE_SIGNING_ALLOWED=NO"])
    subprocess.run(["xcodebuild", "-project", "TideApp.xcodeproj", "-scheme", "TideApp",
                    "-configuration", "Release", "-destination", "generic/platform=iOS",
                    "-archivePath", path, "-derivedDataPath", "build",
                    f"MARKETING_VERSION={version}", f"CURRENT_PROJECT_VERSION={build}",
                    *flags, "archive"], cwd=out / "ios", check=True)
    app = path / "Products/Applications/TideApp.app"
    info = plistlib.loads((app / "Info.plist").read_bytes())
    for key, expected in {"CFBundleIdentifier": config["id"], "CFBundleVersion": build,
                          "CFBundleShortVersionString": version, "DTPlatformName": "iphoneos",
                          "CFBundleDisplayName": config["name"]}.items():
        if info.get(key) != expected:
            sys.exit(f"tide: incorrect archived {key}: {info.get(key)!r}")
    if not info.get("CFBundleIcons") or not (app / "Assets.car").is_file():
        sys.exit("tide: missing compiled app icon")
    privacy = plistlib.loads((app / "PrivacyInfo.xcprivacy").read_bytes())
    if not any(entry["NSPrivacyAccessedAPIType"] == "NSPrivacyAccessedAPICategoryUserDefaults"
               and "CA92.1" in entry["NSPrivacyAccessedAPITypeReasons"]
               for entry in privacy["NSPrivacyAccessedAPITypes"]):
        sys.exit("tide: missing UserDefaults privacy reason")
    if team:
        subprocess.run(["codesign", "--verify", "--strict", app], check=True)
        details = subprocess.check_output(["codesign", "-dv", app], stderr=subprocess.STDOUT, text=True)
        if f"TeamIdentifier={team}" not in details.splitlines():
            sys.exit("tide: signing team does not match")
    print(f"iOS archive: {path}")
