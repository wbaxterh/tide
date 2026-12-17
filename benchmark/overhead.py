"""Estimate input overhead with identical short prompts in fresh OpenCode sessions."""
import argparse
import re
from statistics import median

import pilot
from series import read, validate

PROMPT = "Reply OK."


def measure(root, model, rounds):
    root.mkdir(parents=True)
    pilot.save(root / "plan.json", {"model": model, "rounds": rounds, "prompt": PROMPT,
                                   "minimal_system": pilot.BENCH_SYSTEM})
    rows = []
    for n in range(1, rounds + 1):
        agents = ["build", pilot.MINIMAL]
        if n % 2 == 0:
            agents.reverse()
        for agent in agents:
            path = root / str(n) / agent
            path.mkdir(parents=True)
            prompt = path / "tide.txt"
            prompt.write_text(PROMPT, encoding="utf-8")
            plan = {"model": model, "prompts": {"tide": pilot.digest(prompt)}}
            pilot.generate_opencode(path, model, ["tide"], minimal=agent == pilot.MINIMAL)
            validate(path, plan, "tide", "tide")
            record = read(path / "tide.usage.json")
            usage = record["usage"]
            rows.append({"round": n, "input_with_cache": usage["input"] + sum(usage["cache"].values()),
                         **record})
    if len({row["cli"] for row in rows}) != 1:
        raise ValueError("CLI version changed")
    medians = {agent: median(r["input_with_cache"] for r in rows if r["agent"] == agent)
               for agent in agents}
    pilot.save(root / "results.json", {"median_input_with_cache": medians, "trials": rows})
    print(medians)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name")
    parser.add_argument("--rounds", type=int, default=3)
    parser.add_argument("--model", default="openai/gpt-6.3-astra")
    args = parser.parse_args()
    if (not re.fullmatch(r"[\w-]+", args.name) or args.rounds < 1
            or not re.fullmatch(r"openai/[\w.-]+", args.model)):
        parser.error("Expected a simple name, positive round count and OpenAI model")
    measure(pilot.HERE / "runs" / args.name, args.model, args.rounds)
