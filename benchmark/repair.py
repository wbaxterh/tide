"""Replay one finance compiler failure with a bounded, single-file edit."""
import argparse
import re

import finance
import pilot
from series import read


def excerpt(source, diagnostic):
    lines = source.splitlines()
    location = re.search(r"(?:habits\.mbt|App\.tsx)[:(](\d+)", diagnostic)
    if not location or not 1 <= int(location[1]) <= len(lines):
        raise ValueError("No source location in compiler output")
    line = int(location[1])
    selected = set(range(max(1, line - 8), min(len(lines), line + 8) + 1))
    for i, text in enumerate(lines, 1):
        decl = re.search(r"\b(?:enum|struct|interface|type)\s+(\w+)", text)
        if decl and re.search(rf"\b{re.escape(decl[1])}\b", diagnostic):
            selected.update(range(max(1, i - 1), min(len(lines), i + 8) + 1))
    return sorted(selected)


def apply(source, selected, edit):
    start, end, replacement = edit["start"], edit["end"], edit["replacement"]
    if (type(start) is not int or type(end) is not int or start > end or
            end - start >= 20 or not set(range(start, end + 1)).issubset(selected)
            or not isinstance(replacement, str) or len(replacement) > 1500):
        raise ValueError("Edit exceeds supplied context")
    lines = source.splitlines(keepends=True)
    lines[start - 1:end] = [replacement.rstrip("\r\n") + "\n"]
    return "".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run")
    parser.add_argument("round", type=int)
    parser.add_argument("arm", choices=pilot.FILES)
    parser.add_argument("attempt")
    parser.add_argument("--score", action="store_true", help="Run the reviewed candidate and original change")
    args = parser.parse_args()
    if not all(re.fullmatch(r"[a-zA-Z0-9_-]+", s) for s in (args.run, args.attempt)):
        parser.error("Use simple run and attempt names")
    root = pilot.HERE / "runs" / args.run
    plan = read(root / "plan.json")
    arm = args.arm
    result = next(r for r in read(root / "results.json")["trials"]
                  if r["round"] == args.round and r["arm"] == arm and r["stage"] == "base")
    if result["built"] or not re.fullmatch(r"openai/[\w.-]+", plan["model"]):
        parser.error("Expected a failed base build and an OpenAI model")
    base = root / str(args.round) / "base"
    filename = pilot.FILES[arm]
    cli = finance.verify(base, arm, (root / f"{arm}.txt").read_text(encoding="utf-8"), plan["model"])
    if result["answer_sha256"] != pilot.digest(base / filename):
        raise ValueError("Build error belongs to a different answer")
    source = (base / filename).read_text(encoding="utf-8")
    error = re.sub(r"/mnt/[^\n]*?/examples/todo/", "", result["error"]).replace(str(base), ".")
    selected = excerpt(source, error)
    lines = source.splitlines()
    prompt = (f"Fix this {filename} compiler error without changing behavior. "
              'Return only JSON {"start":number,"end":number,"replacement":"code"}. '
              "Replace one inclusive range of shown lines (max 20). No line numbers in code.\n"
              + error + "\n" + "\n".join(f"{i}: {lines[i-1]}" for i in selected))
    out = base.parent / f"patch-{args.attempt}-{arm}"
    if not args.score:
        out.mkdir()
        (out / f"{arm}.txt").write_text(prompt, encoding="utf-8")
        pilot.generate_opencode(out, plan["model"], [arm])
    if finance.verify(out, arm, prompt, plan["model"]) != cli:
        raise ValueError("CLI version changed")
    # Keep the measured JSON answer separate from the materialized source.
    patched = apply(source, selected, read(out / filename))
    candidate = out / "candidate"
    if args.score:
        manifest = read(out / "manifest.json")
        if (manifest["candidate_sha256"] != pilot.digest(candidate / filename)
                or manifest["base_sha256"] != pilot.digest(base / filename)
                or manifest["usage"] != read(out / f"{arm}.usage.json")
                or patched != (candidate / filename).read_text(encoding="utf-8")):
            raise ValueError("Candidate or input changed")
        change, request = next((path, text) for n, stage, a, path, text in finance.trials(root, plan)
                               if n == args.round and a == arm and stage == "change")
        if finance.verify(change, arm, request, plan["model"]) != cli:
            raise ValueError("CLI version changed")
        checked = pilot.evaluate(candidate, [arm], "base")[arm]
        report = {"repair_tokens": manifest["usage"]["total_tokens"], "base": checked}
        if checked.get("passed"):
            previous = candidate / ("app.wasm" if arm == "tide" else filename)
            report["change"] = pilot.evaluate(change, [arm], "change", previous)[arm]
        pilot.save(out / "recheck.json", report)
        print(report["repair_tokens"], "repair tokens", checked, report.get("change", {}).get("cases"))
        raise SystemExit(0 if report.get("change", {}).get("passed") else 1)
    candidate.mkdir()
    (candidate / filename).write_text(patched, encoding="utf-8")
    pilot.save(out / "manifest.json", {
        "base_sha256": result["answer_sha256"], "candidate_sha256": pilot.digest(candidate / filename),
        "lines": selected, "usage": read(out / f"{arm}.usage.json"),
    })
    print("Review before scoring:", candidate)


if __name__ == "__main__":
    main()
