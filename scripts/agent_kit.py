"""G-03: derive the starter's one-read reference from moon info."""
from pathlib import Path
import re
import sys

import api

ROOT = Path(__file__).resolve().parents[1]
STARTER = ROOT / "scripts/starter"
PUBLIC = ROOT / "website/static/agent/llms.txt"
SKILL = Path(".agents/skills/tide-app/SKILL.md")


def compact(text):
    for full, short in [
        ("Array[Node[Msg]]", "Nodes"), ("Node[Msg]", "N"),
        ("@json.", ""), (" -> ", "->"),
        (" : ", ":"), (", ", ","), (" raise DispatchError", "!"),
    ]:
        text = text.replace(full, short)
    return re.sub(r"\b(Msg|Model|String|Bool|Int32|Double|Array)\b",
                  lambda m: {"Msg": "M", "Model": "X", "String": "S", "Bool": "B",
                             "Int32": "I", "Double": "F", "Array": "A"}[m[0]], text)


def reference():
    lines = [
        "## @tide interface (notation, not source)",
        "M Msg; X Model; S String; B Bool; I Int32; F Double; A Array; N Node[M]; Nodes A[N].",
        "label~: required, label?: optional. Pass label=value. T? nullable. ! raises DispatchError.",
        "Type::method(Self,...) uses instance.method(...). Generics inferred. * means no public constructor.",
        "```text",
    ]
    functions, types = [], []
    listing = iter(api.LISTING.read_text(encoding="utf-8").splitlines())
    for line in listing:
        if match := api.FUNCTION.match(line):
            functions.append(match[1])
            signature = line[match.start(1):]
            if " : " in line[:match.start(1)]:
                signature = line.removeprefix("pub fn")
            lines.append(compact(signature))
        elif match := api.TYPE.match(line):
            types.append(match[1])
            fields = []
            for field in listing:
                if field == "}":
                    break
                if not field.strip().startswith("//"):
                    fields.append(field.strip())
            prefix = "*" if line.startswith("pub struct ") else ""
            title = line[match.start(1):].removesuffix(" {")
            lines.append(prefix + compact(title + "{" + ";".join(fields) + "}"))
        elif line.startswith("pub impl "):
            lines.append(compact(line[4:]))
        elif line.startswith("pub"):
            raise ValueError(f"Unhandled public declaration: {line}")
    if (functions, types) != api.listed():
        raise ValueError("Incomplete agent interface")
    return "\n".join([*lines, "```", ""])


def files():
    agents = (STARTER / "AGENTS.md.in").read_text(encoding="utf-8")
    skill = (STARTER / "SKILL.md.in").read_text(encoding="utf-8").replace("{{api}}", reference().rstrip())
    return {Path("AGENTS.md"): agents, SKILL: skill, Path("llms.txt"): agents + "\n" + skill.split("---\n", 2)[2].lstrip()}


def install(app):
    for path, text in files().items():
        dest = app / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    text = files()[Path("llms.txt")]
    if sys.argv[1:] == ["page"]:
        PUBLIC.parent.mkdir(parents=True, exist_ok=True)
        PUBLIC.write_bytes(text.encode("utf-8"))
    elif sys.argv[1:] == ["check"]:
        if not PUBLIC.exists() or PUBLIC.read_text(encoding="utf-8") != text:
            sys.exit("Stale llms.txt: run python3 scripts/agent_kit.py page")
        print("ok   G-03 agent reference matches moon info")
    elif sys.argv[1:] == ["tokens"]:
        import tiktoken
        encoding = tiktoken.get_encoding("o200k_base")
        counts = {path: len(encoding.encode(value)) for path, value in files().items()}
        for path, count in counts.items():
            print(f"{path}: {count}")
        total = counts[Path("AGENTS.md")] + counts[SKILL]
        print(f"R5 AGENTS.md + skill: {total}/3000 o200k_base tokens")
        if max(total, counts[Path("llms.txt")]) > 3000:
            sys.exit("Primer exceeds the 3000 token budget")
    else:
        sys.exit("usage: agent_kit.py page|check|tokens")
