// Replays traces of the Quint protocol model against the real core (spec V-08).
// Each trace is a list of model steps: tap, push, deliver. This script plays
// the renderer and the phone. It performs every step on the Sudoku core built
// as Wasm, through the same `handle` a native host calls, and requires its own
// bookkeeping to equal the model's state after every step.
//
// Usage: node scripts/replay.mjs path/to/app.wasm traces-dir [--must-disagree]
//
// With --must-disagree the run passes only if some trace disagrees. The gate
// uses it on the model without the version check, to show the replay can see
// a core that behaves differently from the model.
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { loadCore, readNode, Screen } from "../preview/tide-preview.js";

const [wasmPath, tracesDir, flag] = process.argv.slice(2);
if (!wasmPath || !tracesDir || (flag && flag !== "--must-disagree")) {
  console.error("usage: node scripts/replay.mjs app.wasm traces-dir [--must-disagree]");
  process.exit(2);
}
const wasm = readFileSync(wasmPath);

/** An ITF value as plain JavaScript. Quint writes integers as {"#bigint": "3"}. */
function plain(value) {
  if (Array.isArray(value)) return value.map(plain);
  if (value && typeof value === "object" && "#bigint" in value) return Number(value["#bigint"]);
  return value;
}

/** One model state: its variables without the module prefix, and the action that led to it. */
function readState(state) {
  const out = {};
  for (const [name, value] of Object.entries(state)) {
    if (name === "#meta" || name === "mbt::nondetPicks") continue;
    out[name === "mbt::actionTaken" ? "action" : name.split("::").at(-1)] = plain(value);
  }
  return out;
}

function tappable(node, path = [], found = []) {
  if (node.events.includes("Tap")) found.push(path);
  node.children.forEach((child, index) => tappable(child, [...path, index], found));
  return found;
}

/** The renderer and the phone, with the delay the model gives them. */
class Replay {
  constructor(core, seed) {
    this.core = core;
    this.seed = seed;
    this.streams = new Map();
    // The renderer's copy of the screen. Only `apply` is used: patches wait on the wire.
    this.screen = Object.create(Screen.prototype);
    const frame = JSON.parse(core.first_frame());
    this.screen.root = readNode(frame.tree);
    this.absorb(frame);
    this.state = { core: frame.version, shown: frame.version, wire: [], misrouted: false, corrupted: false };
    this.batches = [];
    this.did = "started";
  }

  /** A choice that depends only on the trace and the step, so a failure can be replayed. */
  pick(count) {
    this.seed = (Math.imul(this.seed, 1103515245) + 12345) >>> 0;
    return (this.seed >>> 8) % count;
  }

  /** The phone's side of a message: which streams are open. Calls are left unanswered. */
  absorb(message) {
    for (const stream of message.listen ?? []) this.streams.set(stream.id, stream.name);
    for (const id of message.unlisten ?? []) this.streams.delete(id);
  }

  exchange(request) {
    const reply = JSON.parse(this.core.handle(JSON.stringify(request)));
    this.absorb(reply);
    return reply;
  }

  /** A reply that re-rendered the screen: one more batch on the wire. */
  queue(reply) {
    assert.equal(reply.error, undefined, `the core refused: ${reply.error}`);
    this.state.core = reply.version;
    this.state.wire.push(reply.version);
    this.batches.push(reply.patches);
  }

  /** The user taps something on the screen the renderer has drawn. */
  tap() {
    const targets = tappable(this.screen.root);
    assert.ok(targets.length > 0, "nothing on the shown screen can be tapped");
    const path = targets[this.pick(targets.length)];
    const behind = this.state.shown !== this.state.core;
    const reply = this.exchange({ version: this.state.shown, path, event: "Tap" });
    this.did = `tap at [${path}] from screen ${this.state.shown}`;
    if (reply.error === "stale") {
      this.did += ", refused as stale";
      return "stale tap";
    }
    this.queue(reply);
    this.state.misrouted ||= behind;
    return "tap";
  }

  /** The app changes the screen on its own: a stream fires. */
  push() {
    const open = [...this.streams];
    assert.ok(open.length > 0, "no stream is open to push with");
    const [id, name] = open[this.pick(open.length)];
    const value = name === "app.state" ? ["active", "background"][this.pick(2)] : null;
    this.did = `push by ${name}${value ? ` (${value})` : ""}`;
    this.queue(this.exchange({ signal: id, value }));
    return "push";
  }

  /** The renderer applies the next batch on the wire. */
  deliver() {
    const version = this.state.wire.shift();
    const patches = this.batches.shift();
    assert.ok(patches, "the model delivered a batch the core never sent");
    this.state.corrupted ||= version !== this.state.shown + 1;
    for (const patch of patches) this.screen.apply(patch);
    this.state.shown = version;
    this.did = `deliver batch ${version}`;
    return "deliver";
  }

  /** Stronger than the model's `settled`: with nothing in flight the two trees are equal. */
  checkSettled() {
    if (this.state.wire.length > 0) return false;
    const truth = JSON.parse(this.core.first_frame());
    this.absorb(truth);
    assert.equal(truth.version, this.state.shown);
    assert.deepEqual(this.screen.root, readNode(truth.tree), "renderer and core show different screens");
    return true;
  }
}

async function replay(file, index, counts) {
  const trace = JSON.parse(readFileSync(file, "utf8"));
  const states = trace.states.map(readState);
  const run = new Replay(await loadCore(wasm), index + 1);
  const actions = [];
  for (const [step, state] of states.entries()) {
    const { action, ...model } = state;
    actions.push(action);
    try {
      if (step === 0) assert.equal(action, "init");
      else if (action === "tap") counts[run.tap()] += 1;
      else if (action === "push") counts[run.push()] += 1;
      else if (action === "deliver") counts[run.deliver()] += 1;
      else assert.fail(`the model took an action this replay does not know: ${action}`);
      assert.deepEqual(run.state, model, "the core and the model disagree");
      if (run.checkSettled()) counts.settled += 1;
    } catch (failure) {
      return [
        `${file}, step ${step} (${run.did})`,
        `  steps so far: ${actions.join(" ")}`,
        `  model: ${JSON.stringify(model)}`,
        `  core:  ${JSON.stringify(run.state)}`,
        `  ${failure.message.split("\n")[0]}`,
      ].join("\n");
    }
    counts.steps += 1;
  }
  return null;
}

const files = readdirSync(tracesDir).filter((name) => name.endsWith(".itf.json")).sort();
if (files.length === 0) {
  console.error(`no traces in ${tracesDir}`);
  process.exit(1);
}
const counts = { steps: 0, tap: 0, "stale tap": 0, push: 0, deliver: 0, settled: 0 };
const disagreements = [];
for (const [index, name] of files.entries()) {
  const problem = await replay(join(tracesDir, name), index, counts);
  if (problem) disagreements.push(problem);
}

const summary =
  `${files.length} traces, ${counts.steps} steps agreed: ${counts.tap} taps, ${counts["stale tap"]} stale taps refused, ` +
  `${counts.push} pushes, ${counts.deliver} deliveries, ${counts.settled} settled screens compared`;

if (flag === "--must-disagree") {
  if (disagreements.length === 0) {
    console.error(`replay found no disagreement where one was required (${summary})`);
    process.exit(1);
  }
  console.log(`ok   the replay rejects a model without the version check, as it must:\n${disagreements[0]}`);
} else {
  if (disagreements.length > 0) {
    console.error(`${disagreements.length} of ${files.length} traces disagree with the core. The first:\n${disagreements[0]}`);
    process.exit(1);
  }
  // A replay that never met the interesting cases would pass by saying nothing.
  for (const kind of ["tap", "stale tap", "push", "deliver", "settled"]) {
    if (counts[kind] === 0) {
      console.error(`the traces never exercised: ${kind} (${summary})`);
      process.exit(1);
    }
  }
  console.log(`ok   ${summary}`);
  console.log("replay passed");
}
