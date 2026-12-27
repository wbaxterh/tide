---
id: benchmark
title: Tide vs Expo
description: What the finance pilot measured, what passed and what remains unverified.
---

The target is **half the total tokens** for the same working app, with
comparable visual quality. The finance pilot asks a coding agent to build
a ledger, then add a category breakdown without losing saved entries.

## Agent kit: habit tracker

Start with the short [app guide](./start#agent-kit) for small tasks.
In `kit01`, loading the whole reference added about 2,700 tokens to
the median starter run without improving the pass rate.

| Prompt | First attempts passed | Median total tokens | Compared with Expo |
|---|---:|---:|---:|
| Tide starter (`AGENTS.md`) | 4/4 | 4,495 | 2.0% fewer |
| Tide starter plus full skill | 4/4 | 7,203.5 | 57.1% more |
| Tide hand-written compact primer | 4/4 | 4,445 | 3.1% fewer |
| Expo | 4/4 | 4,586.5 | baseline |

Four rounds rotated the starting order. Each answer used a fresh OpenCode
2.5.1 session, GPT-6.3 Astra at medium effort and the same minimal agent
without tools. The [harness](https://github.com/wbaxterh/tide/tree/main/benchmark#compare-primers)
verified prompt and answer hashes and counted input, cache, output and
reasoning before taking the median. All 16 answers built and passed
creation, filtering, streak and deletion checks. This measures explicitly
supplied prompts on one task. It does not test automatic skill selection,
native visual quality or subscription cost.

## Declarative editor

In `editor01`, the agent supplied a typed draft and field definitions
instead of writing a separate form and list. Both apps passed 14/14
scenarios on the first attempt. Tide used 4,968 tokens for the build
and 4,289 for the change. Expo used 7,465 and 4,844. That is **24.8%
fewer total tokens** (9,257 versus 12,309) and 66.9% fewer output
tokens (1,437 versus 4,343). This is one pair, not a median across runs.

![Editor trial: Tide above Expo on Android, from ledger through validation, correction, summary and breakdown](/img/editor-comparison.png)

On Android the Tide form cleared its error as the fields changed. Expo
kept the error visible until submission. Expo labeled the filters and
gave Food and Travel equal emphasis. Tide's Edit button used a filled
background instead of the requested outline.

## Comparing categories

`peers01` reused the two `editor01` base apps. We asked both agents to
label the units and give the two categories equal weight. Tide used
`metrics_page`, which gives each category the same card. The editor now
outlines Edit while retaining the record name in its spoken label.

![Previous and updated breakdowns on Android, with the outlined Edit action](/img/peer-metrics.png)

Both apps restored the saved lunch and showed 725 cents for Food and
zero for Travel in light and dark modes at 320 dp. Both passed 14/14
functional scenarios. The changes cost 4,261 Tide tokens and 4,870 Expo
tokens. This is a replay of the change, not a second independent build.

## Keyed collections

In `collections01`, both apps passed all 14 functional scenarios without
repairs. OpenCode ran GPT-6.3 Astra at medium effort in fresh sessions.
Both sides received the same task, visual requirements and edit protocol.

| Tokens | Tide | Expo |
|---|---:|---:|
| Initial build | 6,104 | 8,176 |
| Change | 4,568 | 4,763 |
| Total | 10,672 | 12,939 |
| Output alone, included above | 2,426 | 5,062 |

Tide generated 52.1% fewer output tokens. Counting input, cache and
reasoning as well brought the saving down to **17.5%**. In a separate
short-prompt test, even the minimal agent used a median of 2,860 input
tokens for `Reply OK.`. The totals include that overhead.

![Tide above Expo: ledger, summary and breakdown in light and dark modes](/img/finance-comparison.png)

These are Android 15 captures at 320 dp. Expo labeled the units and gave
the categories equal weight. Tide emphasized Food over Travel. Passing
the functional checks does not establish visual parity.

## How much can we conclude?

Both trials cover one model and a small app. A separate ten-change pilot
used 129,656 tokens for Tide and 147,435 for Expo, a 12.1% reduction.
Those runs used different workflows and should not be averaged. The
[full benchmark](./prd) still requires repeated trials across models and
store builds. Token usage does not measure subscription cost.

See the [benchmark commands and trial notes](https://github.com/wbaxterh/tide/tree/main/benchmark).
