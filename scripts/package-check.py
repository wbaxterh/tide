"""G-04: resolve the actual SDK zip in a fresh, offline MoonBit home."""
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[1]
VERSION = re.search(r'^version = "([^"]+)"', (ROOT / "moon.mod").read_text(), re.M)[1]


def check(tmp, target):
    app = tmp / "consumer"
    app.mkdir()
    (app / "moon.mod").write_text('name = "local/coast"\n')
    home = tmp / "moon"
    env = dict(os.environ, MOON_HOME=str(home))
    original = Path(os.environ.get("MOON_HOME") or Path.home() / ".moon")
    home.mkdir()
    for name in ("bin", "lib", "include", "share"):
        (home / name).symlink_to(original / name, target_is_directory=True)
    archive = home / f"registry/cache/wbaxterh/tide/{VERSION}.zip"
    archive.parent.mkdir(parents=True)
    archive.write_bytes((ROOT / f"_build/publish/wbaxterh-tide-{VERSION}.zip").read_bytes())
    index = home / "registry/index/user/wbaxterh/tide.index"
    index.parent.mkdir(parents=True)
    index.write_text(json.dumps({"name": "wbaxterh/tide", "version": VERSION, "yanked": False,
                                 "checksum": sha256(archive.read_bytes()).hexdigest()}) + "\n")

    def run(*cmd):
        subprocess.run(cmd, cwd=app, env=env, check=True)

    run("moon", "add", "--no-update", f"wbaxterh/tide@{VERSION}")
    sdk = app / ".mooncakes/wbaxterh/tide"
    assert f"## {VERSION}\n" in (sdk / "CHANGELOG.md").read_text()
    assert not any((sdk / folder).exists() for folder in ("website", "benchmark", "spec"))
    assert not list(sdk.rglob("*.log")), "Local logs do not belong in the SDK"
    for artifact in ("Generated", "build", "Sudoku.xcodeproj"):
        assert not (sdk / "ios" / artifact).exists(), artifact
    run(sys.executable, sdk / "tide", "new", "harbor")
    run("moon", "test", "examples/harbor")
    run("./tide", "build", target, "harbor")
    if target == "web":
        site = app / "_build/tide/harbor/web"
        screen = subprocess.check_output(["node", "scripts/preview-drive.mjs", "--site", site,
                                          "--tap", "add,add"], cwd=ROOT, text=True)
        assert '#total "2 of 8 glasses"' in screen, screen
        with subprocess.Popen(["./tide", "run", "web", "harbor", "--watch", "--inspect", "--port", "0"],
                              cwd=app, env=env, stdout=subprocess.PIPE, text=True) as server:
            try:
                for line in server.stdout:
                    if line.startswith("http://127.0.0.1:"):
                        with urlopen(line.split()[0] + "app.wasm", timeout=10) as response:
                            assert b"inspect_model" in response.read()
                        break
                else:
                    raise AssertionError("Installed preview did not start")
            finally:
                server.terminate()
        run("./tide", "prebuild", "harbor")
        for host in ("ios", "android"):
            assert (site.parent / host / "Generated/native.c").stat().st_size > 0
    print(f"ok   G-04 {VERSION} independent {target} consumer")


if __name__ == "__main__":
    subprocess.run(["moon", "package"], cwd=ROOT, check=True)
    with TemporaryDirectory() as folder:
        check(Path(folder), sys.argv[1] if len(sys.argv) > 1 else "web")
