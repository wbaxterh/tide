#!/usr/bin/env python3
"""The API reference is written in the code. Every public function carries a
doc comment with an example in a `mbt check` block, which `moon test` runs.
This script turns those comments into the docs page and refuses a public
function that has no words or no tested example.

  scripts/api.py page     write website/docs/api.md
  scripts/api.py check    fail if anything is undocumented or the page is out of date
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LISTING = ROOT / "pkg.generated.mbti"
PAGE = ROOT / "website" / "docs" / "api.md"

# The page's sections, in reading order: a source file and what it is about.
SECTIONS = [
    ("runtime.mbt", "An app and its runtime", "What an app is, and the thing that runs one."),
    ("collection.mbt", "Keyed collections", "Ordered, typed records in the model."),
    ("editor.mbt", "Collection editors", "A list and a form sharing one typed draft."),
    ("widgets.mbt", "Components", "What `view` returns. The set is closed: these ten and no others."),
    ("effects.mbt", "Talking to the phone", "Calls and streams: how an app reaches storage, the clock, or any native module."),
    ("http.mbt", "Network data", "Cancellable requests and model-owned loading states."),
    ("testing.mbt", "Testing", "Driving an app and reading its screen as text, with no device."),
    ("types.mbt", "Nodes and elements", "The data a screen is made of."),
    ("diff.mbt", "Patches", "How one screen becomes the next."),
    ("bridge.mbt", "The bridge", "The JSON a native renderer and the core exchange."),
]

FUNCTION = re.compile(r"^pub fn(?:\[[^\]]*\])? ([\w:]+)\(")
TYPE = re.compile(r"^pub(?:\(all\))? (?:enum|struct|suberror) (\w+)")
FENCE = "```mbt check"


def listed():
    """The public functions and types, from the listing `moon info` writes."""
    functions, types = [], []
    for line in LISTING.read_text(encoding="utf-8").split("\n"):
        if found := FUNCTION.match(line):
            functions.append(found.group(1))
        elif found := TYPE.match(line):
            types.append(found.group(1))
    return functions, types


def items(path):
    """Every public function and type in a source file, with its doc comment."""
    out = []
    for block in path.read_text(encoding="utf-8").split("///|\n")[1:]:
        lines = block.rstrip("\n").split("\n")
        doc = []
        while lines and lines[0].startswith("///"):
            doc.append(lines.pop(0)[3:].removeprefix(" "))
        while lines and lines[0].startswith("#"):
            lines.pop(0)
        if not lines:
            continue
        if found := FUNCTION.match(lines[0]):
            end = next(i for i, line in enumerate(lines) if line.endswith("{"))
            code = lines[: end + 1]
            code[-1] = code[-1].removesuffix("{").rstrip()
            kind = "function"
        elif found := TYPE.match(lines[0]):
            end = next(i for i, line in enumerate(lines) if line == "}")
            code = lines[: end + 1]
            kind = "type"
        else:
            continue
        words, examples, example = [], [], None
        for line in doc:
            if example is None and line.startswith("```"):
                example = [] if line == FENCE else [line]
                if line != FENCE:
                    words.append(line)
            elif example is not None and line == "```":
                if example and example[0].startswith("```"):
                    words.append(line)
                else:
                    examples.append(example)
                example = None
            elif example is not None and not (example and example[0].startswith("```")):
                example.append(line)
            else:
                words.append(line)
        out.append({
            "name": found.group(1),
            "kind": kind,
            "file": path.name,
            "code": "\n".join(code),
            "words": "\n".join(words).strip("\n"),
            "examples": ["\n".join(e) for e in examples],
        })
    return out


def problems(found):
    """What is missing. An empty list means every public function is covered."""
    functions, types = listed()
    by_name = {item["name"]: item for item in found}
    out = []
    for name in functions + types:
        item = by_name.get(name)
        if item is None:
            out.append(f"{name}: public, but not found in a file this page covers")
            continue
        if not item["words"]:
            out.append(f"{name} ({item['file']}): no doc comment")
        if name in functions:
            if not item["examples"]:
                out.append(f"{name} ({item['file']}): no `{FENCE}` example")
            for example in item["examples"]:
                if not re.search(r"^test\b", example, re.M):
                    out.append(f"{name} ({item['file']}): an example has no test in it, so nothing runs")
        # The docs site reads the page as MDX, where a bare brace or angle
        # bracket in prose is code. Keep them inside backticks.
        prose = re.sub(r"```.*?```", "", item["words"], flags=re.S)
        prose = re.sub(r"`[^`\n]*`", "", prose.replace("\n", " "))
        if re.search(r"[{}<>]", prose):
            out.append(f"{name} ({item['file']}): a brace or angle bracket outside backticks")
    for name in by_name:
        if name not in functions and name not in types:
            out.append(f"{name}: documented as public, but `moon info` does not list it")
    return out


def page(found):
    functions = [item for item in found if item["kind"] == "function"]
    lines = [
        "---",
        "id: api",
        "title: API reference",
        "description: Every public function and type in Tide, each function with an example that is run as a test.",
        "---",
        "",
        "<!-- Generated by scripts/api.py from the doc comments in the code. Do not edit. -->",
        "",
        f"Tide's whole public surface is on this page: {len(functions)} functions and "
        f"{len(found) - len(functions)} types. It is",
        "written in the code. Each entry is the doc comment above its declaration,",
        "and `scripts/api.py` turns those comments into this page.",
        "",
        "Every function has an example, and every example is a test. `moon test`",
        "runs them on each change, on the Wasm and JavaScript targets, and the",
        "outputs shown were recorded by running them. A public function with no",
        "words or no example fails [the gate](./verification), and so does this",
        "page when it is out of date. The examples say `@tide.` because that is",
        "how app code names the package.",
        "",
        "This is **tested**, not proved: one example each, not every case.",
        "",
    ]
    for file, title, about in SECTIONS:
        mine = [item for item in found if item["file"] == file]
        if not mine:
            continue
        lines += [f"## {title}", "", about, ""]
        for item in mine:
            lines += [f"### `{item['name']}`", "", "```moonbit", item["code"], "```", ""]
            if item["words"]:
                lines += [item["words"].replace("```mbt", "```moonbit"), ""]
            for example in item["examples"]:
                lines += ["```moonbit", example, "```", ""]
    return "\n".join(lines).rstrip("\n") + "\n"


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    if command not in ("page", "check"):
        sys.exit(__doc__)
    found = []
    for file, _, _ in SECTIONS:
        found += items(ROOT / file)
    wrong = problems(found)
    if wrong:
        print("the API reference is incomplete:", file=sys.stderr)
        for line in wrong:
            print("  " + line, file=sys.stderr)
        sys.exit(1)
    text = page(found)
    functions = sum(1 for item in found if item["kind"] == "function")
    if command == "page":
        PAGE.write_text(text, encoding="utf-8", newline="\n")
        print(f"wrote {PAGE.relative_to(ROOT)}: {functions} functions, {len(found) - functions} types")
    elif not PAGE.exists() or PAGE.read_text(encoding="utf-8") != text:
        sys.exit("website/docs/api.md is out of date: run scripts/api.py page")
    else:
        print(f"api reference: {functions} functions, each with a tested example; {len(found) - functions} types")


if __name__ == "__main__":
    main()
