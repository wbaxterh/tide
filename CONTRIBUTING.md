# Contributing to Tide

Start with the [functional spec](website/docs/spec.md). Find the issue and
comment with the part you want to tackle. For a new feature, open a proposal
before writing code. See the [code of conduct](CODE_OF_CONDUCT.md) and
[private reporting instructions](SECURITY.md).

## How decisions get made

Wes Huber (@wbaxterh) maintains Tide and makes the final call on scope and
releases. Discuss public APIs, bridge changes and new components in an issue
first. Include an example app, alternatives, compatibility costs and the
expected behavior on each renderer. The maintainer records the decision
and rationale in the issue and adds accepted work to `spec/features.json`.
Reopen the discussion with new evidence if the tradeoffs change.

## Send a change

1. Branch from `main`. Use the versions in `toolchain.lock` and the
   [setup instructions](https://wbaxterh.github.io/tide/start).
2. Add a regression test for fixes. For public functions include a tested
   example and run `python3 scripts/api.py page`. For a spec change run
   `python3 scripts/spec.py page`. Record device evidence in
   [verification](website/docs/verification.md).
3. Update `README.mbt.md` in every PR. `README.md` is its symlink.
   Explain what changes for a reader. For maintenance, update the relevant
   setup, verification or dependency note. CI compares the proposed merge
   with its first parent and rejects missing or whitespace-only updates.
4. Stage your edits, run `scripts/gate.sh` and inspect any generated diff.
   Follow [AGENTS.md](AGENTS.md) for renderer checks. Run `npm ci`,
   `npm run check` and `npm run build` in `website/` for docs changes.
5. Link the issue and include commands, results and any untested platforms.
   Use `Refs #N` until the acceptance criteria are met, then `Closes #N`.
   Resolve review threads and wait for the required checks before merging.
