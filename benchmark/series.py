"""V-01: compare full and compact Tide primers against one Expo control per round."""
import argparse
import json
import re
import sys
from itertools import combinations
from pathlib import Path
from statistics import median

import pilot

ARMS = {"full": "tide", "compact": "tide", "expo": "expo"}
KIT = {"starter": "tide", "kit": "tide", "compact": "tide", "expo": "expo"}


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def prepare(root, model, count, kit=False):
    root.mkdir(parents=True)
    arms = KIT if kit else ARMS
    if kit:
        sys.path.insert(0, str(pilot.ROOT / "scripts"))
        import agent_kit
        files = agent_kit.files()
    names = list(arms)
    orders = [names[i % len(names):] + names[:i % len(names)] for i in range(count)]
    for label, arm in arms.items():
        path = root / label
        pilot.prepare(path, compact=label == "compact", arms=[arm])
        if label in ("starter", "kit"):
            primer = files[Path("AGENTS.md")]
            if label == "kit":
                primer += "\n" + files[agent_kit.SKILL]
            task = (pilot.HERE / "habits.md").read_text(encoding="utf-8")
            (path / "tide.txt").write_text(task + "\n" + primer, encoding="utf-8")
            env = read(path / "environment.json")
            pilot.save(path / "environment.json", {**env, "tide_primer": label})
    pilot.save(root / "plan.json", {
        "model": model, "orders": orders, "kit": kit,
        "prompts": {label: pilot.digest(root / label / f"{arm}.txt")
                    for label, arm in arms.items()},
    })


def trials(root, plan):
    arms = KIT if plan.get("kit") else ARMS
    for index, order in enumerate(plan["orders"], 1):
        for label in order:
            yield index, label, arms[label], root / label / str(index)


def validate(path, plan, label, arm):
    metrics = read(path / f"{arm}.usage.json")
    usage = metrics["usage"]
    total = usage["input"] + sum(usage["cache"].values()) + usage["output"] + usage["reasoning"]
    if (metrics["models"] != [plan["model"]] or metrics["effort"] != "medium"
            or metrics.get("unmetered_attempts") or (plan.get("kit") and metrics.get("agent") != pilot.MINIMAL)
            or metrics["turns"] != 1 or not total or total != metrics["total_tokens"]
            or metrics["prompt_sha256"] != plan["prompts"][label]
            or metrics["prompt_sha256"] != pilot.digest(path / f"{arm}.txt")
            or metrics["answer_sha256"] != pilot.digest(path / pilot.FILES[arm])):
        raise ValueError(f"Invalid trial: {path}")
    return metrics["cli"]


def generate(root, plan):
    for index, label, arm, path in trials(root, plan):
        if (path / f"{arm}.usage.json").exists():
            validate(path, plan, label, arm)
            continue
        if (path / pilot.FILES[arm]).exists():
            raise ValueError(f"Answer without usage: {path}")
        path.mkdir(exist_ok=True)
        source = path.parent / f"{arm}.txt"
        if pilot.digest(source) != plan["prompts"][label]:
            raise RuntimeError(f"Changed prompt: {source}")
        (path / source.name).write_bytes(source.read_bytes())
        print(f"Round {index}: {label}", flush=True)
        pilot.generate_opencode(path, plan["model"], [arm], minimal=plan.get("kit", False))


def summarize(rows, kit=False):
    summary = {}
    for label in (KIT if kit else ARMS):
        attempts = [r for r in rows if r["label"] == label]
        summary[label] = {
            "attempts": len(attempts),
            "built": sum(r["built"] for r in attempts),
            "passed": sum(bool(r.get("passed")) for r in attempts),
            "median_input": median(r["usage"]["input"] + sum(r["usage"]["cache"].values())
                                   for r in attempts),
            "median_output": median(r["usage"]["output"] for r in attempts),
            "median_reasoning": median(r["usage"]["reasoning"] for r in attempts),
            "median_tokens": median(r["total_tokens"] for r in attempts),
            "median_seconds": median(r["seconds"] for r in attempts),
        }
    # Never drop failed attempts to make a token comparison look better.
    pairs = combinations(KIT, 2) if kit else [("compact", "full"), ("compact", "expo"), ("full", "expo")]
    for left, right in pairs:
        if all(summary[key]["passed"] == summary[key]["attempts"] for key in (left, right)):
            summary[f"{left}_over_{right}"] = (
                summary[left]["median_tokens"] / summary[right]["median_tokens"])
    return summary


def score(root, plan):
    rows = []
    versions = {validate(path, plan, label, arm)
                for _, label, arm, path in trials(root, plan)}
    if len(versions) != 1:
        raise ValueError("Mixed CLI versions")
    for index, label, arm, path in trials(root, plan):
        result = pilot.evaluate(path, [arm])[arm]
        rows.append({"round": index, "label": label, **result})
        print(index, label, "pass" if result.get("passed") else "fail", flush=True)
    summary = summarize(rows, plan.get("kit", False))
    pilot.save(root / "results.json", {"summary": summary, "trials": rows})
    print(json.dumps(summary, indent=2))
    return all(row.get("passed") for row in rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["generate", "resume", "score"])
    parser.add_argument("name")
    parser.add_argument("--model", default="openai/gpt-6.3-astra")
    parser.add_argument("--rounds", type=int, default=5)
    parser.add_argument("--kit", action="store_true", help="Compare starter, full kit, compact and Expo with the minimal agent")
    args = parser.parse_args()
    if not re.fullmatch(r"[a-zA-Z0-9_-]+", args.name):
        parser.error("Invalid series name")
    if not re.fullmatch(r"openai/[a-zA-Z0-9_.-]+", args.model) or args.rounds < 1:
        parser.error("Expected an openai/model and a positive round count")
    root = pilot.HERE / "runs" / args.name
    if args.command == "generate":
        prepare(root, args.model, args.rounds, args.kit)
    plan = read(root / "plan.json")
    if args.command in ("generate", "resume"):
        if not re.fullmatch(r"openai/[a-zA-Z0-9_.-]+", plan["model"]):
            parser.error("Invalid OpenCode model in plan")
        generate(root, plan)
    else:
        raise SystemExit(0 if score(root, plan) else 1)


if __name__ == "__main__":
    main()
