"""V-01 finance benchmark: paired first builds and one change per answer."""
import argparse
import json
import re
import shutil
from statistics import median

import pilot
import incremental
from series import read, validate

TASK = pilot.HERE / "finance"
STAGES = ("base", "change")


def prepare(root, model, count, design=False, pages=False, layouts=False, lean=False, edits=False,
            *, minimal=False, narrow=False, collections=False, editor=False, peers=False):
    lean = lean or collections or editor
    if edits and not (lean or layouts):
        raise ValueError("Focused changes require --layouts or --lean")
    layouts = layouts or lean
    pages = pages or layouts
    pilot.prepare(root, compact=True)
    for arm, primer in (("tide", "compact"), ("expo", "expo")):
        parts = [TASK / "task.md", pilot.HERE / f"{primer}.md", TASK / f"{arm}.md"]
        if design or pages:
            if arm == "expo":
                parts[1] = TASK / "design-expo.md"
            parts.append(TASK / "design.md")
            if arm == "tide" and pages:
                parts[2] = TASK / "pages-tide.md"
                if layouts:
                    parts.insert(3, TASK / "layouts-tide.md")
                if lean:
                    parts[1:4] = [TASK / "lean-tide.md"]
                if collections:
                    parts.insert(2, TASK / "collection-tide.md")
                if editor:
                    parts[1] = TASK / "editor-tide.md"
            elif arm == "tide":
                parts.append(TASK / "design-tide.md")
        (root / f"{arm}.txt").write_text(
            "\n".join(p.read_text(encoding="utf-8") for p in parts), encoding="utf-8")
    (root / "change.txt").write_bytes((TASK / "change.md").read_bytes())
    if edits:
        (root / "design.txt").write_bytes((TASK / "design.md").read_bytes())
    pilot.save(root / "plan.json", {
        "model": model, "rounds": count, "design": design or pages, "pages": pages,
        "layouts": layouts, "lean": lean, "edits": edits, "collections": collections,
        "editor": editor, "peers": peers, "narrow": narrow, "minimal_system": pilot.BENCH_SYSTEM if minimal else None,
        "hashes": {p.name: pilot.digest(p) for p in root.glob("*.txt")},
    })


def trials(root, plan):
    if plan.get("minimal_system") not in (None, pilot.BENCH_SYSTEM):
        raise ValueError("Benchmark agent prompt changed")
    for name, checksum in plan["hashes"].items():
        if pilot.digest(root / name) != checksum:
            raise ValueError(f"Changed prompt: {name}")
    for n in range(1, plan["rounds"] + 1):
        order = list(pilot.FILES)
        if n % 2 == 0:
            order.reverse()
        for stage in STAGES:
            for arm in order:
                path = root / str(n) / stage
                prompt = (root / f"{arm}.txt").read_text(encoding="utf-8")
                if stage == "change":
                    source = path.parent / "base" / pilot.FILES[arm]
                    request = (root / "change.txt").read_text(encoding="utf-8")
                    code = source.read_text(encoding="utf-8")
                    if plan.get("edits"):
                        prompt = incremental.prompt(arm, code, request, (root / "design.txt").read_text(encoding="utf-8"),
                                                    narrow=plan.get("narrow", False), peers=plan.get("peers", False))
                    else:
                        prompt += "\n" + request + "\n" + code
                yield n, stage, arm, path, prompt


def verify(path, arm, prompt, model):
    file = path / f"{arm}.txt"
    if file.read_text(encoding="utf-8") != prompt:
        raise ValueError(f"Unexpected task or source in {file}")
    return validate(path, {"model": model, "prompts": {arm: pilot.digest(file)}}, arm, arm)


def materialize(path, arm, write=False, *, narrow=False):
    filename = pilot.FILES[arm]
    original = (path.parent / "base" / filename).read_text(encoding="utf-8")
    patched = incremental.apply(original, (path / filename).read_text(encoding="utf-8"), narrow=narrow)
    target = path / "candidate" / filename
    if write and not target.exists():
        target.parent.mkdir(exist_ok=True)
        target.write_text(patched, encoding="utf-8")
    if target.read_text(encoding="utf-8") != patched:
        raise RuntimeError(f"Candidate changed: {target}")
    return target.parent


def stage_agent(plan, stage):
    if stage == "base" and plan.get("reused_base"):
        return plan.get("base_agent", "build")
    return pilot.MINIMAL if plan.get("minimal_system") else "build"


def verify_trial(path, arm, prompt, plan, stage):
    cli = verify(path, arm, prompt, plan["model"])
    if read(path / f"{arm}.usage.json").get("agent", "build") != stage_agent(plan, stage):
        raise ValueError(f"Unexpected agent for {stage} {arm}")
    return cli


def generate(root, plan):
    for n, stage, arm, path, prompt in trials(root, plan):
        if not (path / f"{arm}.usage.json").exists():
            if (path / pilot.FILES[arm]).exists():
                raise ValueError(f"Unmeasured answer in {path}")
            path.mkdir(parents=True, exist_ok=True)
            (path / f"{arm}.txt").write_text(prompt, encoding="utf-8")
            print(n, stage, arm, flush=True)
            pilot.generate_opencode(path, plan["model"], [arm], minimal=stage_agent(plan, stage) == pilot.MINIMAL)
        verify_trial(path, arm, prompt, plan, stage)
        if stage == "change" and plan.get("edits"):
            try:
                materialize(path, arm, write=True, narrow=plan.get("narrow", False))
            except ValueError as error:
                print(n, arm, "invalid edit:", error)


def summarize(rows):
    def inputs(row):
        usage = row["usage"]
        return usage["input"] + sum(usage["cache"].values())

    summary = {}
    for arm in pilot.FILES:
        attempts = [r for r in rows if r["arm"] == arm]
        by_stage = {}
        for stage in STAGES:
            group = [r for r in attempts if r["stage"] == stage]
            by_stage[stage] = {
                "attempts": len(group),
                "built": sum(r["built"] for r in group),
                "passed": sum(bool(r.get("passed")) for r in group),
                "median_tokens": median(r["total_tokens"] for r in group),
                "median_input_including_cache": median(inputs(r) for r in group),
                "median_output": median(r["usage"]["output"] for r in group),
                "median_seconds": median(r["seconds"] for r in group),
            }
        rounds = {r["round"] for r in attempts}
        pairs = [[r for r in attempts if r["round"] == n] for n in rounds]
        summary[arm] = {
            **by_stage,
            "both_passed": sum(all(r.get("passed") for r in pair) for pair in pairs),
            "median_combined_tokens": median(sum(r["total_tokens"] for r in pair) for pair in pairs),
            "median_combined_input_including_cache": median(sum(inputs(r) for r in pair) for pair in pairs),
            "median_combined_output": median(sum(r["usage"]["output"] for r in pair) for pair in pairs),
        }
    interrupted = sum(r.get("unmetered_attempts", 0) for r in rows)
    if interrupted:
        summary["unmetered_attempts"] = interrupted
        summary["usage_note"] = "Reported tokens exclude interrupted requests. No paired ratio."
    elif all(summary[a]["both_passed"] == summary[a]["base"]["attempts"] for a in pilot.FILES):
        summary["tide_over_expo"] = (summary["tide"]["median_combined_tokens"]
                                     / summary["expo"]["median_combined_tokens"])
        # A ratio of medians can hide whether the same framework won each pair.
        paired = []
        for n in sorted({r["round"] for r in rows}):
            totals = {arm: sum(r["total_tokens"] for r in rows
                               if r["round"] == n and r["arm"] == arm) for arm in pilot.FILES}
            paired.append({"round": n, **totals, "saving": 1 - totals["tide"] / totals["expo"]})
        summary["pairs"] = paired
        summary["median_paired_saving"] = median(p["saving"] for p in paired)
        summary["half_token_target_met"] = sum(p["saving"] >= 0.5 for p in paired)
    return summary


def score(root, plan):
    versions = {verify_trial(path, arm, prompt, plan, stage)
                for _, stage, arm, path, prompt in trials(root, plan)}
    if len(versions) != 1:
        raise ValueError("Mixed CLI versions")
    rows = []
    artifacts = {}
    for n, stage, arm, path, _ in trials(root, plan):
        previous = artifacts.get((n, arm))
        if stage == "change" and plan.get("edits"):
            result = {**read(path / f"{arm}.usage.json"), "built": False}
            try:
                candidate = materialize(path, arm, narrow=plan.get("narrow", False))
            except ValueError as error:
                result["error"] = str(error)
            else:
                result["candidate_sha256"] = pilot.digest(candidate / pilot.FILES[arm])
                result.update(pilot.evaluate(candidate, [arm], stage, previous)[arm])
        else:
            result = pilot.evaluate(path, [arm], stage, previous)[arm]
        if stage == "base" and result["built"]:
            artifacts[n, arm] = path / ("app.wasm" if arm == "tide" else "App.tsx")
        rows.append({"round": n, "arm": arm, "stage": stage, **result})
        failed = [key for key, value in result.get("cases", {}).items() if value is not True]
        print(n, stage, arm, "pass" if result.get("passed") else failed or "build/error", flush=True)
    summary = summarize(rows)
    pilot.save(root / "results.json", {"summary": summary, "trials": rows})
    print(json.dumps(summary, indent=2))
    return all(r.get("passed") for r in rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["generate", "resume", "score"])
    parser.add_argument("name")
    parser.add_argument("--model", default="openai/gpt-6.3-astra")
    parser.add_argument("--rounds", type=int, default=5)
    parser.add_argument("--design", action="store_true", help="Include the shared visual brief when generating")
    parser.add_argument("--pages", action="store_true", help="Use the design brief with the page and persistence APIs")
    parser.add_argument("--layouts", action="store_true", help="Add typed editor and summary shortcuts to --pages")
    parser.add_argument("--lean", action="store_true", help="Use the shorter Tide layout primer")
    parser.add_argument("--collections", action="store_true", help="Use the lean guide plus typed keyed records")
    parser.add_argument("--editor", action="store_true", help="Use the declarative editor guide")
    parser.add_argument("--edits", action="store_true", help="Request focused changes in both arms")
    parser.add_argument("--peers", action="store_true", help="Require equal category emphasis and cents labels in both edits")
    parser.add_argument("--reuse-base", help="Replay a measured run's base answers with --edits")
    parser.add_argument("--minimal", action="store_true", help="Use the short primary agent for new requests")
    parser.add_argument("--narrow", action="store_true", help="Show four lines around each edit anchor instead of eight")
    args = parser.parse_args()
    if not re.fullmatch(r"[a-zA-Z0-9_-]+", args.name) or args.rounds < 1:
        parser.error("Expected a series name and positive round count")
    root = pilot.HERE / "runs" / args.name
    if args.command == "generate":
        if (args.narrow or args.peers) and not args.edits:
            parser.error("--narrow and --peers require --edits")
        if args.editor and args.collections:
            parser.error("Choose one of --editor and --collections")
        if args.edits and not (args.layouts or args.lean or args.collections or args.editor or args.reuse_base):
            parser.error("--edits requires --layouts, --lean, --collections, --editor or --reuse-base")
        if args.reuse_base:
            if args.lean or args.pages or args.design or args.layouts or args.collections or args.editor:
                parser.error("--reuse-base inherits the seed primer; omit primer flags")
            if not args.edits or not re.fullmatch(r"[a-zA-Z0-9_-]+", args.reuse_base):
                parser.error("Use --edits and a simple seed name")
            seed = root.parent / args.reuse_base
            old = read(seed / "plan.json")
            if not old.get("layouts") or old["model"] != args.model:
                parser.error("Expected a matched layout series using the same model")
            prepare(root, args.model, old["rounds"], layouts=True, lean=old.get("lean", False), edits=True,
                    minimal=args.minimal, narrow=args.narrow, collections=old.get("collections", False),
                    editor=old.get("editor", False), peers=args.peers)
            plan = read(root / "plan.json")
            if any(plan["hashes"][f] != old["hashes"][f] for f in ("change.txt", "tide.txt", "expo.txt")):
                raise ValueError("Seed prompts differ")
            for n, stage, arm, path, prompt in trials(seed, old):
                if stage == "base":
                    verify_trial(path, arm, prompt, old, stage)
                    dest = root / str(n) / stage
                    dest.mkdir(parents=True, exist_ok=True)
                    for filename in (pilot.FILES[arm], f"{arm}.txt", f"{arm}.usage.json"):
                        shutil.copyfile(path / filename, dest / filename)
            pilot.save(root / "plan.json", {**plan, "reused_base": args.reuse_base,
                                            "base_agent": stage_agent(old, "base")})
        else:
            prepare(root, args.model, args.rounds, args.design, args.pages, args.layouts, args.lean, args.edits,
                    minimal=args.minimal, narrow=args.narrow, collections=args.collections, editor=args.editor,
                    peers=args.peers)
    plan = read(root / "plan.json")
    if not re.fullmatch(r"openai/[a-zA-Z0-9_.-]+", plan["model"]):
        parser.error("Expected openai/model")
    if args.command == "score":
        raise SystemExit(0 if score(root, plan) else 1)
    generate(root, plan)


if __name__ == "__main__":
    main()
