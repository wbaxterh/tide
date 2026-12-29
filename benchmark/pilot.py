"""V-01: first-attempt screen generation, Windows + Ubuntu WSL."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
FILES = {"tide": "habits.mbt", "expo": "App.tsx"}


def run(*args, cwd=HERE, prompt=None, timeout=120):
    result = subprocess.run(args, cwd=cwd, input=prompt, capture_output=True,
                            encoding="utf-8", errors="replace", timeout=timeout)
    if result.returncode:
        raise RuntimeError((result.stderr + result.stdout)[-3000:])
    return result.stdout.strip()


def save(path, data):
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def task(arm, compact=False):
    primer = "compact" if compact and arm == "tide" else arm
    text = (HERE / "habits.md").read_text() + "\n" + (HERE / f"{primer}.md").read_text()
    if primer == "tide":
        api = (ROOT / "pkg.generated.mbti").read_text(encoding="utf-8")
        text += "\n".join(re.findall(
            r"^pub fn\[Msg\] (?:text|button|column|row|list|text_field)\(.*", api, re.M))
    return text


def prepare(folder, compact=False, arms=FILES):
    folder.mkdir(parents=True)
    for arm in arms:
        (folder / f"{arm}.txt").write_text(task(arm, compact), encoding="utf-8")
    save(folder / "environment.json", {
        "tide_primer": ("compact" if compact else "full") if "tide" in arms else None,
        "revision": run("git", "rev-parse", "HEAD"), "node": run("node", "-v"),
        "moon": run("wsl", "-d", "Ubuntu", "--exec", "bash", "-c", "~/.moon/bin/moon version --all"),
        "dependencies": json.loads((HERE / "package.json").read_text())["dependencies"],
    })


def record(folder, arm, text, metrics):
    code = text.strip()
    block = re.fullmatch(r"```[^\n]*\n(.*)\n```", code, re.S)
    answer = folder / FILES[arm]
    answer.write_text((block[1] if block else code) + "\n", encoding="utf-8")
    save(folder / f"{arm}.usage.json", {"answer_sha256": digest(answer),
         "prompt_sha256": digest(folder / f"{arm}.txt"), **metrics})
    print(arm, metrics["total_tokens"], "tokens")


def generate(folder, model):
    if model.startswith("openai/"):
        return generate_opencode(folder, model)
    cli = shutil.which("claude.exe") or shutil.which("claude.cmd")
    if not cli:
        raise RuntimeError("Claude CLI not found")
    version = run(cli, "--version")
    for arm in FILES:
        prompt = (folder / f"{arm}.txt").read_text(encoding="utf-8")
        start = time.monotonic()
        with tempfile.TemporaryDirectory() as empty:
            raw = run(cli, "-p", "--safe-mode", "--strict-mcp-config", "--tools", "",
                      "--no-session-persistence", "--output-format", "json",
                      "--model", model, "--effort", "medium", cwd=empty,
                      prompt=prompt, timeout=600)
        data = json.loads(raw)
        if data.get("is_error"):
            raise RuntimeError(data.get("result", "Generation failed"))
        usage = data["usage"]
        counts = {key: usage[key] for key in ("input_tokens", "output_tokens",
                  "cache_creation_input_tokens", "cache_read_input_tokens")}
        record(folder, arm, data["result"], {
            "cli": version, "requested": model, "models": list(data["modelUsage"]),
            "effort": "medium", "seconds": round(time.monotonic() - start, 2),
            "estimated_usd": data["total_cost_usd"], "usage": counts,
            "total_tokens": sum(counts.values()), "turns": data["num_turns"],
        })


MINIMAL = "tide-bench"
BENCH_SYSTEM = "Return only the requested answer. No tools."


def record_opencode(folder, arm, raw, model, cli, version, agent="build"):
    events = [json.loads(line) for line in raw.splitlines() if line.strip()]
    ends = [event["part"] for event in events if event["type"] == "step_finish"]
    if len(ends) != 1 or ends[0]["reason"] != "stop":
        raise RuntimeError(f"{arm}: expected one completed OpenCode step")
    step = ends[0]
    path = f"/api/session/{step['sessionID']}/message/{step['messageID']}"
    message = json.loads(run(cli, "api", "get", path))["data"]
    record_message(folder, arm, message, model, version, agent)


def record_message(folder, arm, message, model, version, agent, *, interrupted=0):
    if message["finish"] != "stop":
        raise RuntimeError("Incomplete OpenCode message")
    if message.get("agent") != agent:
        raise RuntimeError(f"Expected {agent}, got {message.get('agent')}; fields: {list(message)}")
    ref = message["model"]
    reported = f"{ref['providerID']}/{ref['id']}"
    if reported != model or ref.get("variant") != "medium":
        raise RuntimeError(f"Unexpected OpenCode model: {ref}")
    parts = message["content"]
    if any(part["type"] == "tool" for part in parts):
        raise RuntimeError("Tool use invalidates a first-attempt trial")
    text = "".join(part["text"] for part in parts if part["type"] == "text")
    tokens = message["tokens"]
    total = (tokens["input"] + tokens["output"] + tokens["reasoning"]
             + tokens["cache"]["read"] + tokens["cache"]["write"])
    timing = message["time"]
    record(folder, arm, text, {
        "cli": version, "agent": agent, "requested": model, "models": [reported], "effort": ref["variant"],
        "unmetered_attempts": interrupted,
        "seconds": (timing["completed"] - timing["created"]) / 1000,
        "estimated_usd": message.get("cost") or None,
        "usage": tokens, "total_tokens": total, "turns": 1,
    })


def generate_opencode(folder, model, arms=FILES, *, minimal=False):
    cli = shutil.which("opencode")
    if not cli:
        raise RuntimeError("OpenCode CLI not found")
    version = run(cli, "--version")
    for arm in arms:
        prompt = (folder / f"{arm}.txt").read_text(encoding="utf-8")
        # The shared Windows service may briefly retain a directory handle.
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as empty:
            deny = {"action": "*", "resource": "*", "effect": "deny"}
            agent = MINIMAL if minimal else "build"
            profile = {"permissions": [deny]}
            if minimal:
                profile.update(mode="primary", system=BENCH_SYSTEM)
            save(Path(empty) / "opencode.json", {"agents": {agent: profile}})
            raw = run(cli, "run", "--model", model + "#medium", "--format", "json",
                      "--agent", agent, "--archived", "--title", "Tide pilot", cwd=empty,
                      prompt=prompt, timeout=600)
        record_opencode(folder, arm, raw, model, cli, version, agent)


def build_tide(folder, finance=False):
    # Use the existing bridge, without any example implementation.
    with tempfile.TemporaryDirectory(dir=folder) as directory:
        project = Path(directory)
        for name in ["moon.mod", "moon.pkg", "types.mbt", "runtime.mbt", "widgets.mbt",
                     "diff.mbt", "effects.mbt", "http.mbt", "collection.mbt", "editor.mbt", "bridge.mbt", "testing.mbt"]:
            shutil.copy(ROOT / name, project)
        app = project / "examples/todo"
        app.mkdir(parents=True)
        shutil.copy(ROOT / "examples/todo/moon.pkg", app)
        shutil.copytree(ROOT / "examples/todo/web", app / "web")
        if finance:
            (app / "moon.pkg").write_text(
                'import {\n  "wbaxterh/tide",\n  "moonbitlang/core/json",\n}\n')
            bridge = (ROOT / "examples/sudoku/web/web.mbt").read_text(encoding="utf-8")
            (app / "web/web.mbt").write_text(bridge.replace("@sudoku.", "@todo."), encoding="utf-8")
        shutil.copy(folder / FILES["tide"], app)
        run("wsl", "-d", "Ubuntu", "--exec", "bash", "-ec",
            "export PATH=~/.moon/bin:$PATH; moon build --target wasm-gc --release", cwd=project)
        return shutil.copy(project / "_build/wasm-gc/release/build/examples/todo/web/web.wasm",
                           folder / "app.wasm")


def build_expo(folder, finance=False):
    source = folder / FILES["expo"]
    if finance:
        shutil.copy(HERE / "finance/storage.d.ts", folder)
    run("node", HERE / "node_modules/typescript/bin/tsc", "--ignoreConfig", "--noEmit", "--strict",
        "--skipLibCheck", "--module", "esnext", "--moduleResolution", "bundler",
        "--target", "es2022", "--jsx", "react-jsx", source)
    return source


def evaluate(folder, arms=FILES, stage=None, previous=None):
    results = {}
    for arm in arms:
        build = {"tide": build_tide, "expo": build_expo}[arm]
        entry = results[arm] = {"built": False}
        metrics = folder / f"{arm}.usage.json"
        try:
            if metrics.exists():
                usage = json.loads(metrics.read_text(encoding="utf-8"))
                if "prompt_sha256" in usage and usage["prompt_sha256"] != digest(folder / f"{arm}.txt"):
                    raise RuntimeError(f"Cannot verify original prompt: {arm}")
                if usage.get("answer_sha256") != digest(folder / FILES[arm]):
                    raise RuntimeError(f"Cannot verify original answer: {FILES[arm]}")
                entry.update(usage)
            artifact = build(folder, finance=stage is not None)
            entry["built"] = True
            args = ["node", HERE / "check.mjs", arm, artifact]
            if stage:
                args.append(stage)
            if previous:
                args.append(previous)
            checks = subprocess.run(args,
                                    capture_output=True, text=True, timeout=30)
            if checks.returncode not in (0, 1) or not checks.stdout:
                raise RuntimeError(checks.stderr)
            entry["cases"] = json.loads(checks.stdout.strip().splitlines()[-1])
            expected = {"creation", "filters", "streak", "deletion"}
            if stage:
                expected = {"navigation", "validation", "editing", "filters", "summary", "restore"}
            if stage == "change":
                expected.update({"breakdown", "upgrade"})
            entry["passed"] = checks.returncode == 0 and set(entry["cases"]) == expected and all(
                value is True for value in entry["cases"].values())
        except (RuntimeError, OSError, subprocess.TimeoutExpired, ValueError) as error:
            entry["error"] = str(error)
    return results


def score(folder):
    results = evaluate(folder)
    passed = all(entry.get("passed") for entry in results.values())
    left, right = results.values()
    if (passed and left.get("models") and left["models"] == right.get("models")
            and left["turns"] == right["turns"] == 1 and right["total_tokens"]):
        results["tide_over_expo"] = {
            "tokens": left["total_tokens"] / right["total_tokens"],
            "estimated_usd": (left["estimated_usd"] / right["estimated_usd"]
                              if left["estimated_usd"] is not None and right["estimated_usd"] else None),
        }
    save(folder / "results.json", results)
    print(json.dumps(results, indent=2))
    return passed


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["prepare", "generate", "score"])
    parser.add_argument("trial")
    parser.add_argument("--model")
    parser.add_argument("--compact", action="store_true")
    args = parser.parse_args()
    if not re.fullmatch(r"[a-zA-Z0-9_-]+", args.trial):
        parser.error("use letters, numbers, underscores or hyphens for the trial name")
    if args.model and not re.fullmatch(r"(?:openai/)?[a-zA-Z0-9][a-zA-Z0-9_.-]*", args.model):
        parser.error("expected a model name or alias")
    folder = HERE / "runs" / args.trial
    if args.command == "score":
        raise SystemExit(0 if score(folder) else 1)
    if args.command == "generate" and not args.model:
        parser.error("generate needs --model")
    prepare(folder, args.compact)
    print(folder)
    if args.command == "generate":
        generate(folder, args.model)
