"""T-06: compile an unsigned Release archive in CI without Apple credentials."""
import subprocess

from ios_archive import archive
from prebuild import ROOT, read_manifest

subprocess.run([ROOT / "tide", "prebuild", "sudoku"], cwd=ROOT, check=True)
config, _ = read_manifest(ROOT / "examples/sudoku")
assert config["id"] == "com.hubersoftware.sudoku" and not config["permissions"]
archive(ROOT / "_build/tide/sudoku", "sudoku", config, team=None, version="1.0.0", build="1")
