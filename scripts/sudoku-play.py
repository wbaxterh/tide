"""T-06: produce and check a Play upload from the generated Sudoku host."""
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
import zipfile

from prebuild import ANDROID, ROOT, generate, read_manifest


def require(ok, message):
    if not ok:
        raise SystemExit("Sudoku: " + message)


def output(*args):
    return subprocess.check_output(args, text=True)


def main():
    app = ROOT / "examples/sudoku"
    config, icon = read_manifest(app)
    require(config["id"] == "com.hubersoftware.sudoku" and not config["permissions"],
            "expected the offline Sudoku manifest")
    for key in ("TIDE_KEYSTORE", "TIDE_KEYSTORE_PASSWORD", "TIDE_KEY_ALIAS", "BUNDLETOOL"):
        require(os.getenv(key), f"set {key}; no debug signing fallback")
    store = Path(os.environ["TIDE_KEYSTORE"]).resolve(strict=True)
    alias = os.environ["TIDE_KEY_ALIAS"]
    require(not store.is_relative_to(ROOT), "keep the upload key outside the checkout")
    require(alias.lower() != "androiddebugkey", "use an upload key")
    code = os.getenv("TIDE_PLAY_CODE", "1")
    require(re.fullmatch("[1-9][0-9]{0,9}", code) and int(code) <= 2100000000, "invalid version code")
    name = "1.0.0"
    bundletool = ["java", "-jar", os.environ["BUNDLETOOL"]]
    key = ["keytool", "-exportcert", "-keystore", store, "-alias", alias,
           "-storepass:env", "TIDE_KEYSTORE_PASSWORD"]
    fingerprint = hashlib.sha256(subprocess.check_output(key)).hexdigest()
    target = ROOT / "_build/play" / f"sudoku-{name}-{code}"
    require(not target.exists(), f"{target} already exists; move it or increment TIDE_PLAY_CODE")
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as work:
        work = Path(work)
        generate(app, work, config, icon, ("android",))
        project = work / "android"
        gradle = project / "app/build.gradle.kts"
        text = gradle.read_text()
        # Keep newer compile SDKs (including the minor API DSL) from the host.
        text = re.sub(r"compileSdk = (\d+)", lambda m: f"compileSdk = {max(36, int(m[1]))}", text)
        text = re.sub(r"targetSdk = (\d+)", lambda m: f"targetSdk = {max(36, int(m[1]))}", text)
        text = re.sub(r'versionName = "[^"]+"', f'versionName = "{name}"', text)
        text = re.sub(r"versionCode = \d+", f"versionCode = {code}", text)
        gradle.write_text(text)
        manifest = project / "app/src/main/AndroidManifest.xml"
        tree = ET.parse(manifest)
        tree.find("application").set(ANDROID + "allowBackup", "false")
        tree.write(manifest, encoding="utf-8", xml_declaration=True)
        subprocess.run(["bash", "gradlew", "--no-daemon", "assembleRelease", "bundleRelease"],
                       cwd=project, check=True)
        built = project / "app/build/outputs"
        apk = built / "apk/release/app-release.apk"
        aab = built / "bundle/release/app-release.aab"
        report = output("apksigner", "verify", "--print-certs", apk)
        require(fingerprint in report.lower() and "android debug" not in report.lower(), "unexpected APK signer")
        subprocess.run(["zipalign", "-c", "-P", "16", "4", apk], check=True)
        sig = output("jarsigner", "-verify", "-verbose", "-certs", aab)
        require("jar verified." in sig and "unsigned entries" not in sig, "invalid bundle signature")
        cert = output("keytool", "-printcert", "-jarfile", aab)
        require(fingerprint in cert.replace(":", "").lower(), "bundle signer differs from upload key")
        subprocess.run([*bundletool, "validate", f"--bundle={aab}"], check=True)
        root = ET.fromstring(output(*bundletool, "dump", "manifest", f"--bundle={aab}"))
        require(root.get("package") == config["id"] and root.get(ANDROID + "versionCode") == code
                and root.get(ANDROID + "versionName") == name, "wrong ID or version")
        require(int(root.find("uses-sdk").get(ANDROID + "targetSdkVersion")) >= 36, "target SDK below 36")
        application = root.find("application")
        require(application.get(ANDROID + "debuggable", "false") == "false"
                and application.get(ANDROID + "allowBackup") == "false"
                and application.get(ANDROID + "icon"), "unexpected release flags or missing icon")
        permissions = [p.get(ANDROID + "name") for p in root if p.tag.startswith("uses-permission")]
        require(all(p == config["id"] + ".DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION"
                    for p in permissions), f"review merged permissions: {permissions}")
        with zipfile.ZipFile(aab) as z:
            libs = [p for p in z.namelist() if p.endswith(".so")]
            require({p.split("/")[-2] for p in libs} == {"arm64-v8a", "x86_64"}, "unexpected ABI set")
            for path in libs:
                so = work / "check.so"
                so.write_bytes(z.read(path))
                loads = [line.split()[-1] for line in output("readelf", "-lW", so).splitlines()
                         if line.strip().startswith("LOAD ")]
                require(loads and all(int(v, 0) >= 16384 for v in loads), f"16 KB alignment: {path}")
        ready = work / "ready"
        ready.mkdir()
        for src in (apk, aab):
            shutil.copy2(src, ready / (target.name + src.suffix))
        shutil.copy2(built / "mapping/release/mapping.txt", ready)
        (ready / "upload-certificate.pem").write_text(output(*key, "-rfc"))
        (ready / "SHA256SUMS").write_text("".join(
            f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in sorted(ready.iterdir())))
        ready.rename(target)
        print(f"Verified {target} with upload certificate SHA-256 {fingerprint}")


if __name__ == "__main__":
    main()
