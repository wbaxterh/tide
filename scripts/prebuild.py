"""Generate disposable native hosts from an app's tide.json (T-03)."""
import json
import os
import plistlib
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory
import xml.etree.ElementTree as ET

SDK = Path(__file__).resolve().parents[1]
ROOT = SDK.parents[2] if SDK.parts[-3:] == (".mooncakes", "wbaxterh", "tide") else SDK
STARTER = SDK / "scripts/starter"
ANDROID = "{http://schemas.android.com/apk/res/android}"
PERMISSIONS = {
    "internet": (["INTERNET"], None),
    "camera": (["CAMERA"], "NSCameraUsageDescription"),
    "microphone": (["RECORD_AUDIO"], "NSMicrophoneUsageDescription"),
    "location": (["ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION"], "NSLocationWhenInUseUsageDescription"),
    "contacts": (["READ_CONTACTS"], "NSContactsUsageDescription"),
}


def defaults(name):
    return {"name": name.capitalize(), "id": f"dev.tide.app{name}", "icon": "icon.png",
            "permissions": {"internet": True}}


def read_manifest(app):
    path = app / "tide.json"
    if not path.exists():
        # Examples and starters created before T-03 retain their development IDs.
        return defaults(app.name), STARTER / "icon.png"

    def invalid(reason):
        raise SystemExit(f"tide: {path}: {reason}")

    def text(value):
        return (isinstance(value, str) and value.strip() and value.isprintable()
                and "$(" not in value and "${" not in value)

    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as error:
        invalid(str(error))
    if not isinstance(data, dict) or set(data) != set(defaults(app.name)):
        invalid("expected exactly name, id, icon and permissions")
    if not text(data["name"]) or len(data["name"]) > 64:
        invalid("name must be 1-64 printable characters")
    if not isinstance(data["id"], str) or not re.fullmatch(
            r"[a-z][a-z0-9]*(?:\.[a-z][a-z0-9]*)+", data["id"]) or len(data["id"]) > 150:
        invalid("id must be a lowercase reverse-domain ID like com.example.harbor")
    if not isinstance(data["permissions"], dict):
        invalid("permissions must be an object")
    for key, reason in data["permissions"].items():
        if key not in PERMISSIONS:
            invalid(f"unknown permission {key!r}; choose from {', '.join(PERMISSIONS)}")
        if key == "internet":
            if reason is not True:
                invalid("set internet to true or omit it")
        elif not text(reason):
            invalid(f"{key} needs a human-readable purpose")
    if not text(data["icon"]) or Path(data["icon"]).is_absolute():
        invalid("icon must be an app-relative PNG path")
    icon = (app / data["icon"]).resolve()
    if not icon.is_relative_to(app.resolve()) or not icon.is_file():
        invalid("icon must be a file inside the app directory")
    with icon.open("rb") as stream:
        signature = stream.read(8)
        header = stream.read(18)
    # PNG IHDR: length, type, dimensions, bit depth and RGB colour type.
    if (signature != b"\x89PNG\r\n\x1a\n" or len(header) != 18 or
            struct.unpack(">I4sIIBB", header) != (13, b"IHDR", 1024, 1024, 8, 2)):
        invalid("icon must be a 1024 x 1024, 8-bit RGB PNG without alpha")
    return data, icon


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def android(dest, config, icon):
    host = SDK / "android"
    for file in ("build.gradle.kts", "gradle.properties", "gradlew", "gradlew.bat"):
        shutil.copy2(host / file, dest / file)
    shutil.copytree(host / "gradle", dest / "gradle")
    settings = (host / "settings.gradle.kts").read_text()
    (dest / "settings.gradle.kts").write_text(settings.replace('"sudoku"', '"TideApp"'))
    main = dest / "app/src/main"
    shutil.copytree(host / "app/src/main", main, ignore=shutil.ignore_patterns("jniLibs"))
    shutil.copytree(host / "app/src/debug", dest / "app/src/debug")
    shutil.copytree(ROOT / "assets", main / "assets")
    (main / "res/drawable-nodpi").mkdir(parents=True)
    shutil.copyfile(icon, main / "res/drawable-nodpi/tide_icon.png")
    ET.register_namespace("android", ANDROID[1:-1])
    manifest = ET.parse(main / "AndroidManifest.xml")
    root = manifest.getroot()
    for permission in root.findall("uses-permission"):
        root.remove(permission)
    for key in sorted(config["permissions"]):
        for flag in PERMISSIONS[key][0]:
            root.insert(0, ET.Element("uses-permission", {ANDROID + "name": "android.permission." + flag}))
    app = root.find("application")
    app.set(ANDROID + "label", "@string/tide_name")
    app.set(ANDROID + "icon", "@drawable/tide_icon")
    ET.indent(manifest)
    manifest.write(main / "AndroidManifest.xml", encoding="utf-8", xml_declaration=True)
    (main / "res/values").mkdir()
    strings = ET.Element("resources")
    ET.SubElement(strings, "string", name="tide_name", formatted="false").text = json.dumps(config["name"], ensure_ascii=False)
    ET.ElementTree(strings).write(main / "res/values/strings.xml", encoding="utf-8")
    gradle = (host / "app/build.gradle.kts").read_text()
    # Fail on host template drift rather than silently shipping the reference ID.
    for pattern, replacement in (
        (r'    sourceSets\["main"\]\.assets\.srcDir.*\n', ""),
        (r'        manifestPlaceholders\["tideName"\].*\n', ""),
        # AndroidX also ships 32-bit libraries. Do not advertise an ABI without libtide.
        (r"        applicationId = .*", f'        applicationId = "{config["id"]}"\n'
         '        ndk { abiFilters += listOf("arm64-v8a", "x86_64") }'),
    ):
        gradle, matches = re.subn(pattern, replacement, gradle)
        if matches != 1:
            sys.exit("tide: unexpected Android host settings in app/build.gradle.kts")
    (dest / "app/build.gradle.kts").write_text(gradle + """
val compileTide by tasks.registering(Exec::class) {
    commandLine("bash", "compile-tide.sh")
}
tasks.named("preBuild").configure { dependsOn(compileTide) }
""")
    shutil.copyfile(STARTER / "compile-tide.sh", dest / "app/compile-tide.sh")


def ios(dest, config, icon):
    # Tide's storage module accesses only the app's own UserDefaults domain.
    with (dest / "PrivacyInfo.xcprivacy").open("wb") as stream:
        plistlib.dump({"NSPrivacyAccessedAPITypes": [{
            "NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
            "NSPrivacyAccessedAPITypeReasons": ["CA92.1"],
        }]}, stream)
    for folder in ("Sources", "Core"):
        shutil.copytree(SDK / "ios" / folder, dest / folder)
    shutil.copytree(ROOT / "assets/images", dest / "images")
    catalog = dest / "Assets.xcassets"
    icons = catalog / "AppIcon.appiconset"
    icons.mkdir(parents=True)
    info = {"version": 1, "author": "tide"}
    write_json(catalog / "Contents.json", {"info": info})
    shutil.copyfile(icon, icons / "icon.png")
    write_json(icons / "Contents.json", {"info": info, "images": [
        {"idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "icon.png"}]})
    settings = {
        "PRODUCT_BUNDLE_IDENTIFIER": config["id"], "PRODUCT_NAME": "TideApp",
        "MARKETING_VERSION": "0.1.0", "CURRENT_PROJECT_VERSION": "1", "SWIFT_VERSION": "5.0",
        "SWIFT_OBJC_BRIDGING_HEADER": "Core/tide_ios.h",
        "HEADER_SEARCH_PATHS": "$(SRCROOT)/Core/shim $(SRCROOT)/Generated/include",
        "GENERATE_INFOPLIST_FILE": "YES", "INFOPLIST_KEY_CFBundleDisplayName": config["name"],
        "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
        "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
        "INFOPLIST_KEY_UISupportedInterfaceOrientations": "UIInterfaceOrientationPortrait",
        "TARGETED_DEVICE_FAMILY": "1", "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    }
    if not any(PERMISSIONS[key][1] for key in config["permissions"]):
        settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = "$(inherited) TIDE_NO_PERMISSIONS"
    for key, reason in config["permissions"].items():
        usage = PERMISSIONS[key][1]
        if usage:
            settings["INFOPLIST_KEY_" + usage] = reason
    target = {"type": "application", "platform": "iOS", "deploymentTarget": "16.0",
              "sources": ["Sources", "Core", "Generated", "Assets.xcassets",
                          {"path": "PrivacyInfo.xcprivacy", "buildPhase": "resources"},
                          {"path": "images", "type": "folder", "buildPhase": "resources"}],
              "settings": {"base": settings}}
    write_json(dest / "project.json", {"name": "TideApp", "targets": {"TideApp": target},
               "schemes": {"TideApp": {"build": {"targets": {"TideApp": "all"}},
                                       "archive": {"config": "Release"}}}})


def generate(app, out, config, icon, platforms):
    package = app.relative_to(ROOT) / "native"
    subprocess.run(["moon", "build", package, "--target", "native", "--release"], cwd=ROOT, check=True)
    moon = Path(os.environ.get("MOON_HOME") or Path.home() / ".moon")
    with TemporaryDirectory(dir=out) as tmp:
        for platform in platforms:
            dest = Path(tmp) / platform
            generated = dest / "Generated"
            generated.mkdir(parents=True)
            shutil.copyfile(ROOT / "_build/native/release/build" / package / "native.c", generated / "native.c")
            for file in ("runtime.c", "env.c", "utf.c", "backtrace.c"):
                shutil.copyfile(moon / "lib/runtime" / file, generated / file)
            shutil.copytree(moon / "include", generated / "include")
            if platform == "android":
                android(dest, config, icon)
            else:
                ios(dest, config, icon)
                if sys.platform == "darwin":
                    subprocess.run(["xcodegen", "generate", "--spec", "project.json", "--quiet"], cwd=dest, check=True)
        for platform in platforms:
            project = out / platform
            if project.exists():
                shutil.rmtree(project)
            (Path(tmp) / platform).rename(project)
            print(f"Generated {project}", flush=True)
