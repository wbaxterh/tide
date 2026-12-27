# Tide and Expo pilots (V-01, issue 92)

## Habit tracker

Can one model produce a working screen on the first attempt? This small
Windows trial uses the same task, four interaction checks and medium effort
for each framework. It does not measure the PRD's tokens to a shipped app.

From the repository root in PowerShell, with Python 3.12, Node 24, Ubuntu
WSL with the locked MoonBit in `~/.moon/bin`, and OpenCode v2 signed in
to OpenAI:

```powershell
npm.cmd ci --prefix benchmark
python benchmark/pilot.py generate habits01 --model openai/gpt-6.3-astra
```

Use a new trial name each time. An `openai/` model uses OpenCode. A bare
alias like `sonnet` uses the Claude CLI. Generation makes two requests,
Tide first. Each gets `habits.md` plus its primer in a fresh directory with
tools disabled. Tide also gets the relevant generated widget signatures.
OpenCode archives each session. The pilot reads the assistant message back
from the local service to verify the model and effort and collect usage.
The prompts, answers, environment and usage stay in `benchmark/runs/habits01/`.
Use `prepare` instead of `generate` to create prompts for a manual dry run.
Add `--compact` to either command to replace the Tide primer and signatures
with the short calling examples in `compact.md`. The Expo prompt stays the same.

Review `habits.mbt` and `App.tsx` before scoring. The scorer executes local
code, including the TSX in Node. Only score trusted files. Leave measured
answers unedited. For measured runs the scorer checks each file against the
SHA-256 recorded at generation and skips the build if the bytes changed.

```powershell
python benchmark/pilot.py score habits01
```

The scorer builds Tide to Wasm and drives its actual preview protocol.
For Expo it type-checks against React Native and drives React with stand-in
native controls. Each case starts fresh. A build failure or missed case exits
nonzero. Read `results.json` for individual outcomes. Ratios require two
passing single-turn answers with matching reported models. Token totals include
cache reads and writes. OpenCode totals include its separate reasoning count
and the CLI's context. A zero cost from OpenCode is recorded as unknown
(`null`). CLI dollar estimates are not subscription bills.

## Compare primers

For the generated agent kit use four rounds so each arm starts once:

```powershell
python -B benchmark/series.py generate kit01 --kit --rounds 4
# Review all 16 answers before scoring.
python -B benchmark/series.py score kit01
```

`starter` uses the generated app's `AGENTS.md`, `kit` adds the full
`tide-app` skill, `compact` uses the hand-written primer and `expo` uses
the Expo control. All four use the same minimal agent and habit task.
This measures explicit prompt inclusion, not automatic skill discovery.
Resume with `python -B benchmark/series.py resume kit01`.

For the original three-arm comparison with the Build agent:

```powershell
python -B benchmark/series.py generate primer01 --rounds 5 --model openai/gpt-6.3-astra
# Review the 15 answers in benchmark/runs/primer01/{full,compact,expo}/<round>/
python -B benchmark/series.py score primer01
```

Each round runs the full Tide primer, compact Tide primer and Expo once in
separate OpenCode sessions. The starting position rotates. `plan.json` fixes
the order, model and prompt hashes before generation. If generation stops,
`python -B benchmark/series.py resume primer01` skips verified answers and
requests missing ones. A failed build is a result, never a reason to regenerate.

`results.json` includes every attempt, build and pass counts, and medians
across all attempts. Total tokens are summed per answer before taking the
median. The input column includes cache reads and writes. Ratios compare
median totals only when both groups pass every round. A failed check still
writes the report and returns a nonzero exit status.

This pilot excludes retries, native builds, persistence, accessibility and
visual review. A simulated day makes streaks deterministic. The full benchmark
still needs more models, device checks and store builds.

## Finance tracker

Use the same Windows setup and run `npm.cmd ci --prefix benchmark` first.

```powershell
python -B benchmark/finance.py generate finance01 --rounds 5 --model openai/gpt-6.3-astra
# Review the generated sources before executing them.
python -B benchmark/finance.py score finance01
```

Five rounds make 20 OpenCode requests. Each round builds the ledger, form
and summary in each framework. The first framework alternates by round.
Then each gets its original prompt, the same change request and its own
original source in a fresh session. The change adds a category breakdown.
There is no compiler feedback, even when the original source failed to build.
Use `resume finance01` after an interruption. It verifies completed attempts
and requests only missing ones.

Under `benchmark/runs/finance01/<round>/{base,change}/`, the pilot uses
`habits.mbt` and `App.tsx` as the source filenames for both tasks. Review
both versions. The scorer checks the saved prompt, source and model before
it runs code. It does not sandbox JavaScript.

Six shared scenarios test navigation, validation, edits and deletion,
filters, monthly totals and restore. The changed version must also show
the breakdown and load a ledger written by its own base build. Restarts
recreate the Wasm instance or React module with only the `ledger` string
from an in-memory storage adapter. No phone or real disk storage is tested.

`results.json` reports both stages separately. The combined metric adds
base and change tokens within each round before taking the median, including
the original source sent again. Failed answers stay in the counts. A ratio
requires every build and scenario to pass in both frameworks. This measures
two attempts per framework per round, not total effort to ship.

For passing series, `pairs` shows both totals and the fraction saved in
each round. `median_paired_saving` takes the median of those fractions.
That can differ from subtracting `tide_over_expo` from one, since each
framework's median may come from a different round. `half_token_target_met`
counts pairs where Tide used at most half as many tokens. Output tokens
are reported separately and are already included in the totals.

### Matched design brief

`python -B benchmark/finance.py generate design02 --rounds 1 --design`
adds `finance/design.md` to both arms, with the new Tide APIs and a separate
Expo primer allowing `Pressable` and `useColorScheme`. Do not compare runs
using the old Button-only Expo primer against this brief. Review both sources,
then use `python -B benchmark/finance.py score design02`. Functional checks
use light mode. They do not score visual quality.

For device review use `benchmark/runs/design02/1/change` as `seed` below,
append `design` to both build and Metro commands, and use `design` instead
of `seed` as the device stage. This separates storage from the evolution
run. Start with a fresh design ledger for the empty, error and form shots.
Repeat in dark mode with a separate output folder for the populated ledger,
summary and breakdown. Compare actual screenshots against the brief before
interpreting a token difference.

Use `--pages` instead of `--design` with a new run name to keep that visual
brief and Expo prompt but replace both Tide snippets with `pages-tide.md`
and the existing compact primer. This tests page defaults and typed storage.
Pass `pages` instead of `design` to the build, Metro and device commands
so this variant gets its own Android application ID and Expo storage keys.

### Five matched rounds (`pages02`)

OpenCode v2.5.1, `openai/gpt-6.3-astra`, medium effort. The three prompt
hashes matched `pages01`. Each row counts the first build and its change.

| Round | Tide tokens | Expo tokens | First attempts |
|---|---:|---:|---|
| 1 | 17,041 | 21,754 | Both passed |
| 2 | 17,054 | 21,946 | Tide base failed to compile; upgrade blocked |
| 3 | 17,037 | 19,887 | Both passed |
| 4 | 16,942 | 23,891 | Both passed |
| 5 | 17,246 | 22,142 | Both passed |

The first-attempt score was 63/70 scenarios for Tide and 70/70 for Expo,
counting blocked checks as incomplete. No first-attempt ratio qualifies.
In round 2, `m.screen == Form` required `Eq`. A separate OpenCode request
with the base prompt, compiler diagnostic and original file replaced that
comparison with pattern matching. The repair cost 9,654 tokens. It passed
all six base checks. The original changed answer passed all eight checks
against that repaired base, including the storage upgrade. The change had
been generated from the original file, without repair feedback.

Including that repair, Tide used 94,974 tokens versus Expo's 109,620
(13.4% less overall). The medians were 17,041 and 21,946 (22.4% less).
No round met the half-token target. Only round 1 received an Android visual
review. At 320 dp both apps showed the expected totals in light and dark
mode. Expo distinguished the balance from income and expenses; Tide gave
all three equal emphasis. These totals measure generation, not shipping.

### Targeted compiler repair

For a scored finance run with a failed base build, use a fresh attempt name:

```powershell
python -B benchmark/repair.py pages02 2 tide local01
# Review patch-local01-tide/candidate and the original changed answer.
python -B benchmark/repair.py pages02 2 tide local01 --score
```

The prompt contains the compiler error, numbered lines around the failure
and nearby declarations of types named in the error. The model returns one
JSON edit. The pilot stores that answer under the usual answer filename,
then applies it only in `candidate/`. The scorer checks the measured answer
and reconstructs the edit before building it. It runs the original change
against the repaired base to check storage compatibility. Keep failed
attempts and count each usage record. This is a diagnostic replay, not a
replacement for the original first-attempt score.

Replaying the `pages02` enum error this way cost 4,035 tokens (4,014 input,
21 output) versus 9,654 for the full-file repair. Both passed all 14 checks.
The 58.2% reduction applies to this one repair, not the whole app.

### Layout trial

Use `--layouts` instead of `--pages` to add the editor, summary, positive
integer parser and enum guidance. The shared design brief and Expo prompt
stay the same. Use `layouts` as the Android build, Metro and device stage
to isolate this trial's data from `pages`.

`layouts01` was one pair, not a repeated series. Both passed 14/14
scenarios without repairs. Tide used 7,035 + 9,493 tokens and Expo used
8,484 + 13,073 (23.3% fewer total tokens for Tide). Output alone was
4,638 versus 8,658. The generated Tide app used all three helpers. Its
Android build warned that the internal `MonthlyTotals` type could be `priv`.
On the 320 dp Android emulator the primary balance stood apart from the
other values in both themes. Expo gave the filters more context. The Tide
editor nested cards inside the supplied card. The visual review does not
establish parity.

### Focused source edits

Replay the change on a measured layout series, or generate fresh bases
with a shorter Tide primer. Use a new name for each run.

```powershell
python -B benchmark/finance.py generate edits01 --edits --reuse-base layouts01
python -B benchmark/finance.py generate lean01 --lean --edits --rounds 1
# Review both base files, the raw edits and both reconstructed files first.
python -B benchmark/finance.py score edits01
python -B benchmark/finance.py score lean01
```

`--reuse-base` copies the verified original base prompts, answers and
usage. Combined totals include that original generation once per pair.
Only the change stage makes new requests in a replay. Use `--layouts
--edits` to generate new bases with the longer guide, or `--lean` alone
to keep full-file changes with the shorter guide.

For this breakdown task, `incremental.py` selects lines around the summary,
navigation and data declarations using the same anchors in both languages.
Each arm gets the shared visual brief, change request, a short language
hint and numbered excerpts. This measures the whole editing workflow,
including the smaller prompt, not the effect of patch syntax alone.
The selection rules are specific to this change.

`1/change/` holds the model's edits in the usual source filenames. Each
`@@ start:end` replaces an inclusive range of original lines. The scorer
rejects overlapping ranges and edits outside the excerpts. It reconstructs
the submitted file before checking `1/change/candidate/` against it.
Only the candidate is compiled for the change. Use that directory and
stage `edits` (or `lean` for a separate ledger) in
the Android commands. `results.json` includes input with cache, output,
and totals including reasoning. A malformed edit is a failed attempt.

| One paired trial per workflow | Tide input, base + change | Tide total | Expo total |
|---|---:|---:|---:|
| `layouts01`, full files | 4,718 + 7,021 | 16,528 | 21,557 |
| `edits01`, same bases | 4,718 + 5,296 | 12,627 | 14,731 |
| `lean01`, fresh bases | 4,491 + 5,226 | 12,239 | 14,268 |

With identical base files, the change alone fell from 9,493 to 5,592
tokens for Tide and from 13,073 to 6,247 for Expo. The shorter Tide guide
saved 227 input tokens on the initial request. The fresh trial used
different generated source, so the guide alone cannot explain the change
stage. Both arms passed 14/14 scenarios in each trial. Both edited pairs
also passed Android smoke checks at 320 dp in light and dark mode.
Tide highlighted Food over Travel in both breakdowns, while Expo gave
the categories equal weight. The screens were not visually equivalent.

### Request overhead and narrower edits

```powershell
python -B benchmark/overhead.py overhead01 --rounds 3
python -B benchmark/finance.py generate minimal01 --edits --reuse-base lean01 --minimal
python -B benchmark/finance.py generate narrow01 --edits --reuse-base lean01 --minimal --narrow
python -B benchmark/finance.py generate slim01 --lean --edits --minimal --narrow --rounds 1
```

Use new names. Review generated sources, then run `finance.py score NAME`
for each finance trial. Use `slim` as the device stage for the fresh pair.
`--minimal` selects a temporary primary agent with a short system prompt.
It keeps the same denied tool permissions, model and effort. Each request
checks the agent reported by the service. `--narrow` reduces context from
eight lines to four on either side of each anchor in both arms. Edits to
hidden lines fail. Replays keep their original base usage and agent.

`overhead01` alternated agent order across three pairs of fresh sessions
using `Reply OK.`. All six returned OK. Median input including cache was
3,654 tokens for Build and 2,860 for the minimal agent on OpenCode v2.5.1.
These are short-request baselines including the prompt and provider
framing, not exact counts of OpenCode's system text. They are never
subtracted from the benchmark totals.

| Same `lean01` bases, change stage only | Tide input | Tide total | Expo input | Expo total |
|---|---:|---:|---:|---:|
| Build, eight lines | 5,226 | 5,557 | 5,521 | 5,906 |
| Minimal, eight lines | 4,438 | 4,759 | 4,729 | 5,106 |
| Minimal, four lines | 4,024 | 4,352 | 4,237 | 4,714 |

The two eight-line changes used identical prompt hashes per arm. Four
lines reduced the excerpt from 174 to 121 lines for Tide and 192 to 126
for Expo. All three pairs passed 14 scenarios per framework. Each row
comes from one change per framework and shares the same initial files.

The fresh `slim01` pair passed the functional checks, but an Expo transport
failure left one attempt without usage. The completed retry was recovered
from the archived session. The scorer withholds ratios when a record marks
an unmetered attempt. In a separate fresh pair, `slim02`, Tide used
5,994 + 4,512 tokens and Expo used 7,745 + 4,829. Both passed 14/14 checks.
That is 16.4% fewer total tokens and 44.8% fewer output tokens for Tide in
one fully metered pair. At 320 dp both showed the expected transaction,
balance and breakdown in both themes. Expo restored the prior test ledger;
Tide started empty. Expo labeled the filters and colored a negative balance
red. Tide showed total expenses above the two categories.

### Typed collection trial

`python -B benchmark/finance.py generate collections01 --collections --minimal --edits --narrow --rounds 1`
adds the keyed collection API to the lean Tide prompt. Expo keeps the
same prompt. Review the original files, edits and candidates before scoring.
Use `collections` for the Android build, Metro and device stage. On the
dedicated emulator, append `--crud` to the Tide device command to create
a second item, filter, rename, restart, delete and restart again. This
expects a test ledger containing only the smoke check's Lunch record.

In `collections01` both apps passed 14/14 scenarios without repairs. Tide
used 6,104 + 4,568 tokens versus Expo's 8,176 + 4,763. Tide used 17.5%
fewer total tokens and 52.1% fewer output tokens (2,426 versus 5,062).
Compared with `slim02`, Tide saved 61 output tokens but added 168 input
and 59 reasoning tokens. The net increase was 166 tokens. One pair per
configuration cannot isolate the effect of the collection API.

After dismissing a stalled Android System UI dialog, both unchanged apps
passed the 320 dp light and dark checks. Tide also passed `--crud`.
Expo labeled units and gave both categories equal weight; Tide highlighted
Food above Travel. See `runs/collections01/shots/comparison.png` locally.

### Declarative editor trial

`python -B benchmark/finance.py generate editor01 --editor --minimal --edits --narrow --rounds 1`
uses the editor guide for Tide and the same Expo brief as `collections01`.
Review both candidates before `python -B benchmark/finance.py score editor01`.
Use `editor` as the Android stage and `--crud` for the Tide restart check.

Both passed 14/14 scenarios without repairs. Tide used 4,968 + 4,289
tokens versus Expo's 7,465 + 4,844. Savings were 24.8% overall and 66.9%
on output (1,437 vs 4,343). Each configuration has only one matched pair.
Both Android apps passed in light and dark modes and Tide passed `--crud`.
See `website/static/img/editor-comparison.png` for the device captures.

### Equal category totals

`python -B benchmark/finance.py generate peers01 --edits --minimal --narrow --peers --reuse-base editor01`
reuses the original app files and their usage. Both change prompts ask
for equal emphasis and cents labels. Tide also gets the `metrics_page`
signature. Review the edits, then run `python -B benchmark/finance.py score peers01`.
Use the `editor` Android stage to check the upgrade.

The changes cost 4,261 Tide tokens and 4,870 Expo tokens. Both apps passed
14/14 functional scenarios. Combined totals of 9,229 and 12,335 include
the original base once each. This replay shares its bases with `editor01`
and does not count as an independent full build.

## Ten changes to the same app

`evolve.py` starts from the two changed answers in round 1 of `finance01`.
Score that pair first. Keep the answers and `app.wasm` in place. This run
needs Ubuntu WSL with Bubblewrap and Node 22 or newer at `/usr/bin/node`.

```powershell
python -B benchmark/evolve.py tide
python -B benchmark/evolve.py expo
```

Each side gets the ten entries of `finance/requests.json` in order. The
same command resumes by verifying and rerunning recorded work. Each fresh
OpenCode session receives the cumulative requirements and the latest source.
On failure it also gets compiler or scenario diagnostics for up to two
repairs. The next request starts only after all checks pass. A failed build
still costs tokens. A stopped sequence is incomplete, not a shorter win.

The compiler runs locally. `finance/isolated.sh` runs the generated apps in
Bubblewrap without network access, with read-only access to the driver,
dependencies and current and preceding builds. Each step adds a scenario
to the previous eight plus all earlier requests. The upgrade case starts
with a ledger written by the preceding passing build.

`runs/evolve01/{tide,expo}/results.json` records checks, tokens and model
seconds for each attempt. Totals exclude the starting pair, builds, local
test time and Android checks. This is one trajectory per framework.

### Android smoke test

Review the source before running it on the `tide` emulator. In Ubuntu WSL
from the repo root, load `~/android-env.sh` and add `~/.moon/bin` to PATH.
Install Expo Go for SDK 58 on `emulator-5554`. Use a dedicated Metro workspace
(`TIDE_EXPO_DIR`, default `~/tmp/tide-finance01`). The script writes the app
entry point and AsyncStorage adapter there. Launch Metro in another terminal.

```sh
seed=benchmark/runs/finance01/1/change
shots=benchmark/runs/evolve01/shots
bash benchmark/finance/android.sh "$seed/habits.mbt"
adb -s emulator-5554 install -r "$seed/ledger.apk"
python3 benchmark/finance/device.py tide seed "$shots"
# Separate terminal: bash benchmark/finance/expo.sh "$seed/App.tsx"
python3 benchmark/finance/device.py expo seed "$shots"
```

Dismiss the Expo Go introduction on first launch. For the upgrade, build
and install the final passing Tide answer with `-r`. Stop Metro and run
`bash benchmark/finance/expo.sh <final-App.tsx>` in the same workspace.
The server runs in CI mode and can keep serving the old bundle if only the
source file changes. Run both device commands with `final` instead of `seed`.
Keep the same emulator, application
IDs and project. The test saves Lunch in the original app and reads it
after upgrade. It checks the balance and comparison and captures screenshots.
Tide runs a debug APK and Expo runs inside Expo Go. This is a rendering and
persistence check, not a comparison of release builds.
