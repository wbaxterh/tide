"""V-01: evolve a passing finance pair, counting every change and repair."""
import argparse
import json
from pathlib import Path
import re
import subprocess

import finance
import pilot
from series import read

FEATURES = read(finance.TASK / "requests.json")
BASE = {"navigation", "validation", "editing", "filters", "summary", "restore",
        "breakdown", "upgrade"}
REPAIRS = 2


def check(path, arm, previous, step):
    build = pilot.build_tide if arm == "tide" else pilot.build_expo
    try:
        artifact = build(path, finance=True)
    except RuntimeError as error:
        text = str(error).replace(str(path), ".")
        text = re.sub(r"/mnt/c/.*?/examples/todo/", "", text)
        return {"built": False, "error": text}
    args = ["wsl", "-d", "Ubuntu", "--exec", "bash", "finance/isolated.sh", arm,
            artifact.relative_to(pilot.HERE).as_posix(), previous.relative_to(pilot.HERE).as_posix(),
            str(step)]
    checked = subprocess.run(args, cwd=pilot.HERE, capture_output=True, encoding="utf-8",
                             errors="replace", timeout=60)
    if checked.returncode not in (0, 1) or not checked.stdout:
        raise RuntimeError(checked.stderr[-1500:])
    cases = json.loads(checked.stdout.strip().splitlines()[-1])
    if set(cases) != BASE.union(list(FEATURES)[:step]):
        raise RuntimeError("Scenario set does not match the change list")
    failures = {name: value for name, value in cases.items() if value is not True}
    return {"built": True, "cases": cases,
            "error": json.dumps(failures, ensure_ascii=False) if failures else None}


def evolve(root, seed, arm):
    model = read(seed / "plan.json")["model"]
    if not re.fullmatch(r"openai/[a-zA-Z0-9_.-]+", model):
        raise ValueError("Expected an OpenAI model")
    initial = seed / "1/change"
    source = initial / pilot.FILES[arm]
    metrics = read(initial / f"{arm}.usage.json")
    if pilot.digest(source) != metrics["answer_sha256"]:
        raise ValueError("Seed changed")
    path = root / arm
    path.mkdir(parents=True, exist_ok=True)
    brief = (seed / f"{arm}.txt").read_text(encoding="utf-8")
    brief += "\n" + (seed / "change.txt").read_text(encoding="utf-8").split("Return the full")[0]
    brief += ("\nWork incrementally. Preserve all previous behavior, control IDs and saved data. "
              "Use short labels and ensure all controls are reachable on a narrow Android phone. "
              "Keep the same storage API. Return only the complete replacement file.\n")
    previous = initial / ("app.wasm" if arm == "tide" else "App.tsx")
    baseline = check(initial, arm, seed / "1/base" / previous.name, 0)
    if baseline["error"]:
        raise RuntimeError(baseline)
    rows = []
    for step, (feature, request) in enumerate(FEATURES.items(), 1):
        brief += f"\n{step}. {request}\n"
        feedback = ""
        for attempt in range(REPAIRS + 1):
            folder = path / f"{step:02}-{feature}" / str(attempt)
            folder.mkdir(parents=True, exist_ok=True)
            prompt = brief + feedback + "\nCurrent file:\n" + source.read_text(encoding="utf-8")
            usage = folder / f"{arm}.usage.json"
            source = folder / pilot.FILES[arm]
            if not usage.exists():
                if source.exists():
                    raise ValueError(f"Unmeasured answer: {source}")
                print(arm, step, feature, attempt, flush=True)
                (folder / f"{arm}.txt").write_text(prompt, encoding="utf-8")
                pilot.generate_opencode(folder, model, [arm])
            if finance.verify(folder, arm, prompt, model) != metrics["cli"]:
                raise ValueError("CLI version changed")
            result = check(folder, arm, previous, step)
            row = {"step": step, "feature": feature, "attempt": attempt, **read(usage), **result}
            rows.append(row)
            pilot.save(path / "results.json", {
                "model": model, "seed_sha256": metrics["answer_sha256"],
                "total_tokens": sum(r["total_tokens"] for r in rows),
                "seconds": sum(r["seconds"] for r in rows),
                "passed": sum(not r["error"] for r in rows), "attempts": rows,
            })
            if not result["error"]:
                previous = folder / previous.name
                break
            feedback = "\nFix this compiler or test failure in the current file:\n" + result["error"]
            print(feedback[:500], flush=True)
        else:
            raise SystemExit(f"Stopped at {feature} after {REPAIRS} repairs")
    print(arm, "all requests passed", source)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("arm", choices=pilot.FILES)
    parser.add_argument("--seed", default="finance01")
    parser.add_argument("--name", default="evolve01")
    args = parser.parse_args()
    if not all(re.fullmatch(r"[a-zA-Z0-9_-]+", n) for n in (args.seed, args.name)):
        parser.error("Use simple run names")
    runs = pilot.HERE / "runs"
    evolve(runs / args.name, runs / args.seed, args.arm)
