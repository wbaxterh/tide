"""V-01: edit selected original lines without resending the full ledger."""
import re


def context(source, *, narrow=False):
    lines = source.splitlines()
    # Use the same change-specific anchors and window in both languages.
    anchors = re.compile(r"summary|balance|expenses|monthly|(?:^|\W)back\b|"
                         r"\b(?:type|struct|enum|interface)\s+(?:Screen|Transaction|Entry|Msg|Model)\b|"
                         r"match .*screen|match msg|useState<Screen>", re.I)
    selected = set()
    radius = 4 if narrow else 8
    for i, line in enumerate(lines, 1):
        if anchors.search(line):
            selected.update(range(max(1, i - radius), min(len(lines), i + radius) + 1))
    if not selected:
        raise ValueError("No summary context found")
    return selected


def prompt(arm, source, request, design, *, narrow=False, peers=False):
    selected = context(source, narrow=narrow)
    excerpt = "\n".join(f"{i}:{line}" for i, line in enumerate(source.splitlines(), 1)
                        if i in selected)
    guide = {
        "tide": ("MoonBit 1.0: use pattern matching on enums, ///| before declarations. "
                 "@tide.summary_page(title,(key,label,value),[(key,label,value)],back=msg,"
                 "subtitle=s,trailing=(key,label,msg),depth=2) uses strings; last 3 args optional."),
        "expo": ("Expo React Native, strict TSX. Reuse existing components and styles. "
                 "Put testID directly on Text and Pressable or Button."),
    }
    if peers:
        design += "\nGive both category totals equal visual weight and label the units in cents."
        guide["tide"] += " For peers use @tide.metrics_page(title,[(key,label,value)],back=msg,subtitle=s,depth=2)."
    return (request.split("Return the full replacement")[0] + "\n" + design + "\n" + guide[arm]
            + "\nOnly render the active screen. Return ONLY minimal source edits. Each starts with "
            "a line @@ start:end followed by raw replacement code. Replace inclusive ORIGINAL line "
            "numbers, no overlaps. To insert, repeat an anchor line with added code. "
            "Only replace shown lines. No fences or line numbers in code.\n" + excerpt)


def apply(source, answer, *, narrow=False):
    selected = context(source, narrow=narrow)
    lines = source.splitlines(keepends=True)
    parts = re.split(r"(?m)^@@ (\d+):(\d+)[ \t]*\n", answer)
    if parts[0].strip() or len(parts) == 1:
        raise ValueError("Expected @@ start:end replacements")
    edits = []
    for i in range(1, len(parts), 3):
        first, last = int(parts[i]), int(parts[i+1])
        if not (1 <= first <= last <= len(lines)) or not selected.issuperset(range(first, last+1)):
            raise ValueError("Replacement outside supplied lines")
        edits.append((first, last, parts[i+2]))
    boundary = len(lines) + 1
    for first, last, code in sorted(edits, reverse=True):
        if last >= boundary:
            raise ValueError("Overlapping edits")
        lines[first-1:last] = [code.rstrip("\n") + "\n"] if code else []
        boundary = first
    return "".join(lines)
