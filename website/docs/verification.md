---
id: verification
title: Verification
description: Every correctness claim Tide makes, how it is checked, and how strong the check is.
---

Tide borrows its verification approach from
[Selûne](https://github.com/CharlesHoskinson/selune): state each claim, attach
evidence, and never report a check stronger than it is.

The core checks run in `scripts/gate.sh`, locally and in CI.

The headless preview driver (T-20) passes tap keys and typed text to
Chrome as DevTools argument values. `scripts/preview-drive-check.sh`
checks the screen after three taps, both screenshots and rejection of
an unknown key. It does not check native controls.

The separate `benchmark/series.py` pilot tests generated habit trackers for
creation, filtering, streaks and deletion. It drives Tide through Wasm and
React through stand-in native controls. It measures first attempts only.
`benchmark/finance.py` also checks a change to an existing app. The new
version must read the ledger saved by the original version. Both use a
simulated string store. Neither pilot checks native layout or measures
tokens to a store build.

`benchmark/evolve.py` starts with a passing finance pair. It reruns the
existing scenarios and adds one for each of ten requests. Compiler and
test failures go back to the model for up to two repairs per request.
`benchmark/finance/device.py` separately checks the starting and final
apps on Android with Compose and Expo Go. It saves a transaction, then
looks for it after the upgrade. This smoke test does not cover every
feature on a device.

## Contribution and governance (G-05)

The [contribution guide](https://github.com/wbaxterh/tide/blob/main/CONTRIBUTING.md)
explains who decides API changes and what to include in a PR. The gate
checks that each PR updates the tested README. Report vulnerabilities
through [GitHub's private form](https://github.com/wbaxterh/tide/security/advisories/new).

The [CodeQL workflow](https://github.com/wbaxterh/tide/actions/workflows/codeql.yml)
has six jobs. Check each language result: a green setup run can still
exclude Swift if automatic project discovery fails. The Swift job uses
the same generated Simulator build as iOS CI. It scans the app target,
not the UI test bundle or the MoonBit source.

## Brand artwork (G-10)

The [moon and wave](./brand) was inspected on paper and dark backgrounds
at 128 and 40 px, with the favicon at 64, 32 and 16 px. The README and
docs use the same textured print of the vector artwork. The starter check
compares each generated native icon with the app's source PNG.

## Android upload builds (T-06)

On an Android 16 emulator, upgrading the signed APK from build 1 to 2
kept the correct 5 from the Galaxy A16 puzzle and removed four wrong
entries. Replaying the opening moves rejected the 8 and 9, flashed green
for the 7 and restored only the 7 after restart. A full game also passed.
These S-08 checks used local APKs. The Play update and native iOS feedback
still need verification.

The signed APK passed a full game, timer pause and restart checks on
Android 15 and 16 emulators. The Android 16 timer check passed on retry
with only one emulator running. In a separate debug check at 320 dp wide,
the preview and Android 16 agreed within 0.93 dp across 516 Sudoku layout
measurements, including the mixed heading and Privacy button row (T-14).

The [Play build](./sudoku#google-play) produced Sudoku 1.0.0 (1) for
`com.hubersoftware.sudoku` with target API 36 and minimum API 28.
`apksigner` and `jarsigner` verified the release APK and AAB. Both used
the same non-debug upload certificate. Google's bundletool 1.18.3 validated
the bundle and reported `PAGE_ALIGNMENT_16K`. The native libraries for
ARM64 and x86-64 passed the ELF alignment check. The merged manifest has
no internet permission. These are local checks, not Play Console approval.

Bundletool generated locally debug-signed splits from the signed AAB for
an Android 16 x86-64 emulator. Easy, Medium, Hard, Notes, dark mode and
returning from Privacy worked at 1080 × 2340. At 1080 × 1920 and 400 dpi
the keypad required scrolling. Play delivery and physical ARM64 testing
remain pending.

## iPhone archives (T-06)

`scripts/ios-archive-check.py` asks Xcode for an **unsigned** Release
archive of Sudoku targeting `iphoneos`. It checks the app ID, display name,
version, build, compiled icon and UserDefaults privacy reason. The gate also
checks that removing permission declarations disables the protected API
module. Only [the signed command](./ios#make-a-signed-archive) checks the
code signature and team. CI has no Apple signing identity. A physical
iPhone run, Organizer validation and TestFlight installation remain manual.

## Independent SDK (G-04)

`python3 scripts/package-check.py` packages the working tree and resolves
that zip through an isolated local MoonBit index. A separate module creates
Harbor, runs its test, taps Add twice in the browser and generates both
native projects. The Android and iOS jobs build the packaged starter with
their platform SDKs. The isolated index tests packaging, not public
availability. Verify a release with the [independent project](./start#independent-project)
commands in a fresh directory.

On December 28, 2026, `moon add wbaxterh/tide@0.1.0` downloaded the
[published SDK](https://mooncakes.io/docs/wbaxterh/tide). Its SHA-256
matched the clean release archive. Harbor passed its MoonBit test, showed
`2 of 8 glasses` after two browser taps and generated both native projects.
The [Android build](https://github.com/wbaxterh/tide/actions/runs/52388589898)
and [Simulator build](https://github.com/wbaxterh/tide/actions/runs/52388589931)
used the isolated archive test above.

## Agent kit (G-03)

`scripts/agent_kit.py check` compares the published `llms.txt` source with
the templates and `pkg.generated.mbti` after `moon info`. `scripts/cli-check.py`
checks all three files in a new app before running its tests and preview.

With `tiktoken` 0.14.0 installed, run `python3 scripts/agent_kit.py tokens`.
Using `o200k_base`, the app instructions cost 220 tokens and the skill
2,641, including its metadata and the interface for 83 functions and
34 types. The combined `llms.txt` costs 2,820. These are file counts.
Agent defaults, tool results and generated answers add to session usage.

## Creating and running apps (T-02)

`scripts/cli-check.py` creates a uniquely named starter in the checkout.
The gate checks invalid names and overwrite refusal, runs the starter's
test and taps twice in the compiled Wasm preview. Android CI launches
the generated package, checks its ID and reads back Add and Reset. The
macOS job installs the generated app, relaunches it with a scripted tap
and reads the resulting Simulator outline. These checks exercise development
builds, not distribution signing or installation on a physical phone.

The first passing native runs used different generated apps:
[Android](https://github.com/wbaxterh/tide/actions/runs/51180378405)
checked Add and Reset, and [iOS](https://github.com/wbaxterh/tide/actions/runs/51180378456)
read `1 of 8 glasses` after Add.

## Runtime permissions (P-12)

The Access example tests denial, limited and full access, a missing host
and a malformed answer with simulated MoonBit replies. Chromium reports
`Unavailable` without requesting browser access. `scripts/permission-check.py`
drives the Android Contacts dialog and checks the app's accessibility tree
and package grant. The Simulator check uses `simctl privacy` to change
Contacts authorization and reads the renderer outline. It does not drive
the iOS prompt. The [Simulator run](https://github.com/wbaxterh/tide/actions/runs/51450967549)
read both states. Camera, microphone and location still need device checks.

## Native project generation (T-03)

`scripts/cli-check.py` changes the starter's ID, name, icon path and
permissions. The gate checks both project outputs, rejects bad manifests
and regenerates without camera access to check stale declarations disappear.
Android CI reads the package ID on screen and inspects the APK label, icon
and permissions. Each packaged Android ABI must contain `libtide.so`.
The Simulator job reads the installed app's Info.plist and
compiled asset catalog. Both jobs tap Add in the generated app. The tests
cover declarations, not runtime authorization or distribution signing.

## Native hot reload (T-04)

`scripts/native-watch-check.py android` and `scripts/native-watch-check.py ios`
create a starter, tap Add, introduce a compiler error, then save a corrected
label. Android also taps Add during the error and again after recovery.
The timer starts before writing the corrected source and ends when the
host receives an acknowledgement after two display callbacks. The test
requires under two seconds and separately reads back the label and count
from Android accessibility nodes or the Simulator's renderer outline.
This measures a warm edit, not initial installation or pixel presentation.

On December 23, 2026, the [Android emulator](https://github.com/wbaxterh/tide/actions/runs/51444151819)
took 209 ms and the [iOS Simulator](https://github.com/wbaxterh/tide/actions/runs/51444151735)
took 819 ms. Both retained the count and passed the generated project checks.

## Preview live reload (T-17)

The gate creates a disposable starter, launches `--watch` and taps twice
in Chromium. Three consecutive label edits must each take less than one
second from writing the file to reading the changed label in both skins
and waiting two animation frames. One local WSL2 run measured 538, 463
and 462 ms. This excludes startup and measures browser rendering, not
native frame time.

The check also introduces a compiler error, changes the increment and
tries an incompatible model. It checks that the previous app stays
interactive and the next compatible build resumes the latest count.

## Preview inspector (T-09)

`scripts/inspector-check.js` drives Budget in Chromium. It matches the
launch storage call to its reply, pins an edit while saving and checks
the saved model, outgoing call, patches and incoming tap. It enters
markup as text, checks the 100-step limit and clears history while
keeping the draft in both inputs. The CLI check also verifies that
the static starter Wasm omits the model inspection export.

## Preview device settings (T-15)

`scripts/device-check.js` measures the display, status bar and space left
for the app on six profiles in both orientations in Chromium. It checks
150% type, Arabic clock digits, automatic and explicit direction, theme
and URL changes. Resetting settings must preserve the original screen
node, version and outline. The inspector test rotates Budget and checks
both unsaved inputs without sending a MoonBit message. These checks test
browser profiles, not the accuracy of a physical device's insets.

## Obligations

| Claim | Method | Strength | Evidence |
|---|---|---|---|
| A digit that `can_place` accepts appears nowhere in its row, column or box | `moon prove` with Z3 | **proved** | `examples/sudoku/rules`, 6 goals in the package |
| Starting from a blank or correct square, `checked_digit` leaves it unchanged on a wrong guess and accepts the answer or an erase | `moon prove` with Z3 | **proved** | S-08, relative to the supplied answer |
| All nine candidates on each open square agree with the solver for seed 2 at all three levels. A seed 1 save from the first Play build keeps correct progress. | `moon test` | **tested** | `examples/sudoku/sudoku_test.mbt` |
| Sudoku array reads stay inside the 81 cells | `moon prove` | **proved** | same package |
| Patches rebuild the next tree | 2,000 random tree pairs per run | **tested** | `tide_test.mbt` |
| Reversing 1,000 keyed rows emits one reorder and no replacements | Compare the complete patch and rebuilt tree | **tested** | `tide_test.mbt` |
| Identical trees produce no patches | same random run | **tested** | `tide_test.mbt` |
| An event never reaches a node the user did not see | Quint model, 8,000 random traces of 40 steps | **simulated** | `spec/protocol.qnt`, module `versioned` |
| The renderer never applies a patch to the wrong screen | same model | **simulated** | invariant `intact` |
| The app hears the answer to a call at most once | same model | **simulated** | invariant `once` |
| The app hears nothing from a stream after closing it | same model | **simulated** | invariant `quiet` |
| The core refuses an event from an older screen | unit test | **tested** | `tide_test.mbt` |
| The core behaves as the model says, step for step | 200 model traces per run, replayed on the Wasm core | **tested** | `scripts/replay.mjs`, `examples/probe` |
| Every public function has an example, and the example does what the [reference](./api) shows | `moon test` runs the examples; `scripts/api.py check` refuses a function without one | **tested** | the doc comments in the core's `.mbt` files |
| A rejected budget edit leaves the saved total intact, correction clears the error, reset restores the last save and theme changes preserve edits | Drive the model and compare the patched tree with the new view | **tested** | `examples/budget/budget_test.mbt` |
| Generated puzzles have exactly one solution | solver count in tests | **tested** | `examples/sudoku/sudoku_test.mbt` |
| A full game reaches "Solved" | scripted play through the runtime | **tested** | same file |

Strength words, weakest to strongest: **tested** (examples pass),
**simulated** (random traces of a model), **proved** (a solver discharged every
goal for all inputs).

## Proofs

The Sudoku rules are a proof-enabled package. Contracts sit next to the code:

```moonbit
pub fn find_in_row(board : FixedArray[Int], row : Int, digit : Int) -> Int? where {
  proof_require: is_board(board),
  proof_require: in_nine(row),
  proof_ensure: result => row_search_ok(board, row, digit, result),
} {
  ...
}
```

Predicates live in `rules.mbtp`. `moon prove` translates both to Why3 and Z3
discharges the goals in about two seconds.

The prover was checked against a deliberate bug: a loop that stops one column
early fails with a timeout on the postcondition.

## Protocol model

`spec/protocol.qnt` models the core and a host it does not trust to keep up.
The renderer draws patches late, so a tap can come from an old screen. The
phone answers calls and sends stream events, and it may answer a call twice
or send an event on a stream the app has already closed.

The model has four instances. One is the protocol as built. Each of the
others has one check removed:

| Module | Check removed | Invariant | Result |
|---|---|---|---|
| `versioned` | none | all of them | hold |
| `unversioned` | a tap from an older screen is refused | `routed` | fails |
| `doubling` | an answer to a call not being waited on is refused | `once` | fails |
| `leaking` | an event from a stream the app closed is dropped | `quiet` | fails |

The gate requires the last three to fail. A model that cannot see the bug it
guards against is not evidence.

The gate also requires five states to be reachable in `versioned`, because an
invariant that never meets its case holds for no reason:

| State | Meaning | Invariant it keeps honest |
|---|---|---|
| `lateTap` | the renderer is behind and the user can still tap | `routed` |
| `queued` | two patch batches are in flight at once | `intact` |
| `caughtUp` | the wire has drained after at least one change | `settled` |
| `answeredCall` | a call has been answered and the host can answer it again | `once` |
| `closedStream` | a stream has been closed and the host can still send on it | `quiet` |

### Replay against the code

A model says nothing about code it is not tied to. So the gate asks Quint for
200 traces of `versioned` and `scripts/replay.mjs` performs each one on the
real core, built as Wasm and driven through `handle`, the same function a
native host calls. The script plays the renderer and the phone.

The app it runs is the probe, `examples/probe`. The model chooses at random
whether a message makes a call and whether it opens or closes a stream. A real
app decides that for itself and could not follow. The probe does what each
message tells it: it has one button per choice, and an answer or a stream
event carries the choice with it.

| Model step | What the replay does |
|---|---|
| `tap` | presses the button for the model's choice on the screen the renderer has drawn, with that screen's version |
| `answer` | answers a call, sometimes one already answered |
| `signal` | sends an event on a stream, sometimes one already closed |
| `deliver` | applies the oldest patch batch in flight to the renderer's tree |

The replay keeps its own account from what the core says and nothing else: its
replies, the calls it makes and the streams it starts and stops. After every
step that account must equal the model's state: the versions, the batches in
flight, the calls waiting and spent, the streams open and closed, and the
failure flags. Whenever nothing is in flight the renderer's tree must equal
the core's, which is stronger than the model's `settled`.

Two guards keep the replay honest. It fails if the traces never produced one
of the ten cases a step can meet, among them a refused tap, a refused second
answer and a dropped late event. And the trace that breaks each weakened
model is replayed too. It must be rejected because the model set that model's
failure flag and the core did not.

## Accessibility audit

Each platform's own audit runs over the Sudoku screen in three states: the
first screen, a game in play with a selected square, a clash and notes, and
the same in dark mode. It also runs over [the gallery](#the-gallery), at
rest, in use and in dark mode, so every component is audited and not only
the ones Sudoku draws.

| Platform | Audit | Run by |
|---|---|---|
| Android | Google's Accessibility Test Framework, 13 checks over the tree of nodes TalkBack reads, with a screenshot for contrast | `scripts/android-audit.sh`, in CI |
| iOS | `performAccessibilityAudit` in an XCUITest | `scripts/ios-touch.sh`, in CI |

Each Android audit writes a separate run directory under
`_build/android-audits/<example>/` with the findings, Gradle output and
available instrumentation results. A successful Gradle exit without a
recorded accessibility scan fails the script. The Android workflow collects
these directories and the budget screenshots in `android-accessibility`.

One kind of finding is exempt and counted in the output: the squares of the
board and the digits of the pad are nine across, and nine touch targets of 48
dp (44 points on iOS) do not fit across a phone. On Android they must still be
24 dp each way.

The audit has found two real defects so far. A selected square said
"selected" in its label, and Android's check for redundant descriptions
flagged it. Selected is a state of a button now, which each screen reader
announces in its own words. And the dimmed label of a disabled button failed
the contrast check, because the label did not say it was part of a disabled
control. It does now.

Android's contrast check estimates colours from a screenshot, and the
estimate depends on the screen. On a 160 dpi emulator it read the near-black
label of a level button as grey, a ratio of 1.89, because at that density
the edges of small text outnumber its solid pixels. CI runs the audit on a
phone's screen at 440 dpi, narrowed to 320 dp, where the same label passes.
On iOS each kind of check is its own pass, because all of them in one pass
ran out of Apple's time limit.

Disabled is enforced in the core, not left to the renderer: a disabled
control has no handler, so an event for it is refused as `NotListening`.

The Android run also uses a named action the way TalkBack would. A square
the player filled offers Erase in the actions menu, the test performs it
through the system's accessibility interface, and the square empties. A
given offers no such action. XCUITest has no way to perform a named action,
so on iOS the core test is the only check that one arrives.

An audit is not a person using a screen reader. Nobody has yet played a game
with TalkBack or VoiceOver on.

### HTTP and remote lists

`examples/reports/reports_test.mbt` cancels an in-flight load, starts a
new one and injects a stale response. It checks timeout, bad data, empty
and populated states. The gate runs `scripts/http-check.mjs` with the
real Wasm example, the preview Fetch module and a loopback server under
Node. It checks retry, refresh, a binary POST with a header, the response
limit, timeout and socket closure on cancellation. This does not exercise
browser CORS or native TLS.

In a separate Chromium run, both preview skins rendered the surf report
from the local server. Retry, refresh, cancel and load worked across
origins. These browser skins do not verify either native host.

On Android 15, `scripts/android-reports-check.py` checked the HTTP 503,
empty list, populated rows, cancellation and reload against a local server.
With `--audit`, the native accessibility audit ran 13 checks in each of
five states with zero findings and no exemptions. The sample tests a GET
with a header. The binary POST and timeout checks above use Fetch.
The [iOS Simulator run](https://github.com/wbaxterh/tide/actions/runs/50077000560)
passed retry, refresh, cancellation and reload before pictures were added.

### Images (C-06)

The `image` example checks the lowered properties. `scripts/image-check.js`
uses Chromium with controlled fetch responses and real image decoding. It
checks a pending request across redraws, cancellation on source replacement,
the bundled file, invalid bytes and paths, fit modes, label, height and
reuse of a successful download. On Android the reports check reads three
content descriptions. The emulator screenshot shows the network coastline,
bundled pier and error text. The [iOS Simulator run](https://github.com/wbaxterh/tide/actions/runs/50121344017)
checked the three labels, two loaded states and the error value.

### Progress indicators (C-12)

`tide_test.mbt` checks that the percentage stays in range and that a
patch back to unknown progress removes the old value. The gallery snapshots
cover both modes. In the gate, `scripts/progress-check.js` drives both
Chromium skins from a spinner through 0%, 40% and 100% and back. It checks
the visible label, accessible name and percentage, and verifies that reduced
motion stops the spinner. The native gallery checks the indicator roles,
labels and the 40% value through the platform accessibility APIs.

### Declarative editor

`editor_test.mbt` drives a filtered notebook through the runtime. It
checks loading, blank names, duplicate names in a hidden folder, correction,
cancel, moving a note between folders, renaming and deleting. It tests
when the editor signals an accepted mutation. These are tests, not proofs.

The Android 15 `editor01` app rejected a blank form, accepted a corrected
entry and showed the expected totals in both themes. The `--crud` check
renamed a filtered record and verified both the rename and deletion after
separate restarts.

On an iPhone 16 Simulator running iOS 18.5, `NotesUITests` rejected a blank
name and a duplicate hidden by the Work filter. It corrected the draft,
canceled a change of name and folder, then renamed the visible note.
The test uses the field and record-specific button labels in the accessibility
tree. Apple's accessibility audit passed on the two-note list. This was not
a live VoiceOver session. Run `scripts/ios-build.sh notes` followed by
`scripts/ios-touch.sh notes` to repeat it.

### Keyed collections

`collection_test.mbt` checks that renaming a record in a filtered list
preserves order and hidden rows. It rejects collisions and missing original
keys. It also feeds a stored JSON array to a fresh runtime and checks that
failed reads, broken JSON, bad records and duplicate keys cannot trigger a
write. These are executable examples and runtime tests, not proofs.

On the Android 15 emulator, `benchmark/finance/device.py tide collections`
with `--crud` renamed Bus to BusPass while Lunch was filtered out. After
a force stop both rows returned. After deleting BusPass and restarting,
only Lunch remained and the balance was -725.

After a relaunch, the iOS Notes test switched from Work only to All notes
and read both names in their original order, including the renamed note.
It deleted the renamed note and relaunched again. The deleted note stayed
gone and the hidden note retained its Home folder.

### Budget form

The [Android run](https://github.com/wbaxterh/tide/actions/runs/52180233923)
and [Simulator run](https://github.com/wbaxterh/tide/actions/runs/52180233885)
cover C-21 validation, D-23 restoration and N-01 navigation. The Simulator
test `testBudgetThemesAndEmptyHistory` also checks the empty history, badge,
notice and form actions in light Ocean and dark Plum (C-22, C-23, L-02).
It reads accessibility elements, not pixel colors.

The `C-22/C-23` core test in `tide_test.mbt` switches between `edit_page`
and `summary_page`, checks Cancel, Save, Back and a header action, and
rebuilds the summary from patches. It checks that only the primary number
has metric styling. This is a tree check, not a visual comparison.

`examples/budget/budget_test.mbt` feeds the last JSON write into a fresh
runtime, checks that eleven saves leave the latest ten in order, and checks
that failed reads, malformed JSON and invalid limits cause no write.
`python3 scripts/android-budget-check.py` uses the debug budget APK on the
test emulator. It resets the example, changes the limit to $725, force-stops
the process, and reads the amount from both the summary and Recent saves.
It opens the saved entry and presses Android Back twice, checking the
history and then the editor. The core test opens an older entry and checks
that returning leaves the latest limit intact without a storage write.

`scripts/android-build.sh debug budget` followed by `scripts/android-audit.sh budget`
checks that the Android accessibility node exposes the validation message,
an invalid save leaves the total alone, and a corrected save becomes the reset
point. It opens the confirmation twice: Android Back keeps the draft and
Discard restores the saved value. The audit covers Ocean, Ocean with an
error, Plum in dark mode, empty and populated history, and a saved entry.
It checks the sample palettes, not arbitrary app colors or a live TalkBack session.
On Android 15 at 320 dp, all six states passed 13 checks each without
exemptions. The system Back key returned from detail to history and then
to the editor. That run used three-button navigation, not a swipe gesture.

The SwiftUI [Budget test passed in the iOS Simulator](https://github.com/wbaxterh/tide/actions/runs/49942784279).
It rejected invalid input, saved a corrected limit, confirmed a reset and
restored the limit after relaunch. From a saved budget, an edge swipe
returned to history and the Back button returned to the editor. This
check does not cover the separate collection editor or VoiceOver.

### Comparing metrics

The `metrics_page` example checks the text trees of two equally styled
cards and the empty state. The editor test checks the outlined Edit
action and both record-specific labels. The [Android comparison](./benchmark#comparing-categories)
shows the result at 320 dp. These are snapshots and visual inspection,
not a screen reader assessment.

### Keyed moves (I-07)

MoonBit tests cover a reverse, mixed insertions and deletions, edits inside
a moved row, kind changes and duplicate keys. The Wasm gallery check keeps a
reference to the Name field through two moves and checks its input path.
In a separate Chromium run both skins retained focus and the caret while
typing and clearing the name. The preview recreates DOM elements.

The native gallery checks split typing into two operations. The first letter
moves the Name field above its greeting. The rest must arrive without
another tap. This tests continuity of editing, not frame rate or recycling.

## The gallery

Sudoku draws text, buttons and grids. A check that passes on Sudoku says
nothing about a text field or a toggle. `examples/gallery` is one screen
with every component in every state it can be in, and both hosts can be
built with it as their core. Then each platform reads it back.

| What is read off the device | Android emulator | iOS Simulator |
|---|---|---|
| Seven texts are shown, and `3/9` is said as "3 of 9" | yes | yes |
| A tap is counted; a button is disabled until there is something to clear | yes | yes |
| The selected one of two buttons moves | yes | yes |
| A button with spoken words says them, and still works | yes | yes |
| Typing reaches the core, with the field in view above the keyboard | yes | yes |
| The focused Name field moves and accepts the rest of the name without a second tap | yes | yes |
| A disabled field is reported as disabled | yes | yes |
| A field keeps its label, and so its name, once it holds a value | yes | yes |
| A toggle switches; a disabled one is reported as disabled | yes | yes |
| An image is described | yes | yes |
| The spinner and bar have labels and the bar reports 40% | yes | yes |
| A grid of four is two by two, and a cell works | yes | yes |
| A list of three rows is one under the other, moving with the screen | yes | yes |
| A named action is performed and reaches the core | yes | no: XCUITest cannot perform one |
| The platform's accessibility audit, at rest, in use and in dark mode | 0 findings | 0 findings |

`scripts/android-gallery-check.py`, `scripts/android-audit.sh gallery` and
`scripts/ios-touch.sh gallery` run these in CI on every push. This is
**tested**, on an emulator and a Simulator, on one screen size each.

Its first runs found what Sudoku could not show:

- On Android the keyboard pushed the window off the top of the screen and
  the field being typed in was not drawn.
- On Android a field's spoken words were its content description, which a
  screen reader may say in place of what was typed.
- On iOS four colours were under the contrast Apple's audit asks for: the
  accent on the two deeper shades, a danger button's label, and danger text.
- The preview drew no shade on a button outside a grid, did not dim a
  disabled toggle, and showed a broken picture for an image.

- On Android a field's words rode on its hint, so a field that held a value
  had no name for a screen reader. A field now takes a `label`, drawn with
  it, which stays once there is a value.

What the gallery does not show: where a centered or end-aligned text lands;
and a heading on iOS, which XCUITest cannot ask about.

A list that fills is not in the gallery, because it fixes the screen. The
to-do example has one. `scripts/android-todo-check.py` adds 14 items and
checks on the emulator that the count above the list and the button below
it never move, that the last item is reached by scrolling the list, and
that a switch in the scrolled list reaches the core. `scripts/ios-touch.sh
todo` does the same in the Simulator with 16 items, by dragging the list,
and then runs Apple's audit over the scrolled screen. Both run in CI on
every push. This is **tested**, on an emulator and a Simulator, on one
screen size each.

The to-do list's first audit on iOS found one thing the gallery could not:
its field shares a row with a button, and its hint, "What needs doing?",
would have been cut off at the larger text sizes. The renderer now draws
the hint itself and shrinks it to fit, down to half size. What is typed is
still one line that scrolls.

## What is not verified

- **The proofs cover the rules package only.** The core uses growable arrays,
  maps and closures, which `moon prove` does not support yet, so the core is
  tested, not proved.
- **Proof integers are unbounded.** Overflow is not modeled. Sudoku indexes
  stay under 81, so this does not bite here.
- **The model is simulated, not exhaustively checked.** Exhaustive checking
  needs Apalache and a JVM, which the gate does not install yet.
- **Parts of calls and streams are outside the model.** It has no call
  without an answer, no answer that is an error, and no id the core never
  issued. It does not say when two requests are the same stream. Those are
  tested, not modeled.
- **The model is tied to the code by test, not by proof.** The replay covers
  200 random traces per run, the probe app and the Wasm build. It shows the
  runtime agreed with the model on those traces, not that it always will.
  Sudoku is not replayed: it decides its own calls, so it cannot follow a
  trace.
- **The main run is smaller than it was.** It was 20,000 traces of about 16
  steps. Traces now run to the 40 step limit, so it is 8,000 traces to keep
  the gate under a minute: about the same number of steps.
- **An example is one case.** Each public function's example shows it
  working once. It says nothing about the arguments it does not use. The
  reference's words are read by a person, not checked.
- **The trust base** is Z3, Why3 and MoonBit's translation to Why3.
- **Not adopted from Selûne:** the MARS obligation compiler, Lean proofs, and
  sandboxed worktree cells. The table above is kept by hand.

## Running it

```sh
scripts/gate.sh
```

Tool versions are pinned in `toolchain.lock`: MoonBit, Z3 and Quint.
