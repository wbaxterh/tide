// Replays traces of the Quint protocol model against the real core (spec V-08, V-02).
// Each trace is a list of model steps: tap, answer, signal, deliver. This script
// plays the renderer and the phone. It performs every step on the probe app
// (examples/probe) built as Wasm, through the same `handle` a native host calls,
// and requires its own bookkeeping to equal the model's state after every step.
//
// The probe does what each message tells it, so the choices the model makes at
// random (make a call or not, open or close a stream) can be carried out: a tap
// presses the button for that choice, an answer or a stream event carries it.
//
// The bookkeeping is kept from what the core says and nothing else: its replies,
// the calls it makes and the streams it starts and stops.
//
// Usage: node scripts/replay.mjs path/to/probe.wasm traces-dir [--must-disagree=FLAG]
//
// With --must-disagree=FLAG the run passes only if some trace disagrees, and
// the first thing it disagrees about is FLAG: the model sets it and the core
// does not. The gate uses it on the models with a check removed, to show the
// replay can see a core that behaves differently from the model.
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { loadCore, readNode, Screen } from "../preview/tide-preview.js";

const [wasmPath, tracesDir, option] = process.argv.slice(2);
const expected = option?.match(/^--must-disagree=(misrouted|doubled|leaked)$/)?.[1];
if (!wasmPath || !tracesDir || (option && !expected)) {
  console.error("usage: node scripts/replay.mjs probe.wasm traces-dir [--must-disagree=misrouted|doubled|leaked]");
  process.exit(2);
}
const wasm = readFileSync(wasmPath);

/** An ITF value as plain JavaScript. Integers come as {"#bigint": "3"}, sets as {"#set": [...]}. */
function plain(value) {
  if (Array.isArray(value)) return value.map(plain);
  if (value && typeof value === "object") {
    if ("#bigint" in value) return Number(value["#bigint"]);
    if ("#set" in value) return plain(value["#set"]).sort((a, b) => a - b);
    if ("#tup" in value) return plain(value["#tup"]);
    return Object.fromEntries(Object.entries(value).map(([name, inner]) => [name, plain(inner)]));
  }
  return value;
}

/** One model state: its variables without the module prefix, the action that led to it and what it chose. */
function readState(state) {
  const model = {};
  for (const [name, value] of Object.entries(state)) {
    if (name.startsWith("#") || name.startsWith("mbt::")) continue;
    model[name.split("::").at(-1)] = plain(value);
  }
  const picks = {};
  for (const [name, option] of Object.entries(plain(state["mbt::nondetPicks"] ?? {}))) {
    if (option.tag === "Some") picks[name] = option.value;
  }
  return { action: state["mbt::actionTaken"], picks, model };
}

function find(node, key, path = []) {
  if (node.key === key) return path;
  for (const [index, child] of node.children.entries()) {
    const found = find(child, key, [...path, index]);
    if (found) return found;
  }
  return null;
}

const sorted = (set) => [...set].sort((a, b) => a - b);

/** The renderer and the phone, with the delay the model gives them. */
class Replay {
  constructor(core) {
    this.core = core;
    // The renderer's copy of the screen. Only `apply` is used: patches wait on the wire.
    this.screen = Object.create(Screen.prototype);
    this.batches = [];
    this.version = 0;
    this.shown = 0;
    this.wire = [];
    this.misrouted = false;
    this.corrupted = false;
    this.nextId = 0;
    this.asked = new Set();
    this.spent = new Set();
    this.open = new Set();
    this.closed = new Set();
    this.doubled = false;
    this.leaked = false;
    // The app names a stream by a label in its arguments. The core names it by id.
    this.labels = new Map();
    const frame = JSON.parse(core.first_frame());
    this.screen.root = readNode(frame.tree);
    this.version = this.shown = frame.version;
    this.absorb(frame);
    this.did = "started";
  }

  /** What this replay believes, in the shape of a model state. */
  get state() {
    return {
      asked: sorted(this.asked),
      closed: sorted(this.closed),
      core: this.version,
      corrupted: this.corrupted,
      doubled: this.doubled,
      leaked: this.leaked,
      misrouted: this.misrouted,
      nextId: this.nextId,
      open: sorted(this.open),
      shown: this.shown,
      spent: sorted(this.spent),
      wire: [...this.wire],
    };
  }

  /** The phone's side of a message: the calls the core made and the streams it started or stopped. */
  absorb(message) {
    for (const call of message.calls ?? []) {
      if (call.reply) this.asked.add(call.id);
      this.nextId = Math.max(this.nextId, call.id + 1);
    }
    for (const stream of message.listen ?? []) {
      this.open.add(stream.id);
      this.labels.set(stream.id, stream.args.label);
      this.nextId = Math.max(this.nextId, stream.id + 1);
    }
    for (const id of message.unlisten ?? []) {
      this.open.delete(id);
      this.closed.add(id);
    }
  }

  /** Sends one message. If the screen changed, its patches go on the wire. Returns the reply. */
  exchange(request) {
    const reply = JSON.parse(this.core.handle(JSON.stringify(request)));
    this.absorb(reply);
    if (!reply.error && reply.version !== this.version) {
      assert.equal(reply.version, this.version + 1, "one message changed the screen more than once");
      this.version = reply.version;
      this.wire.push(reply.version);
      this.batches.push(reply.patches);
      reply.changed = true;
    }
    return reply;
  }

  /** The instruction the probe reads from an answer or a stream event. */
  instruction({ changes, makeCall, op }) {
    const told = { change: changes, call: makeCall, op: op.tag.toLowerCase() };
    if (op.tag === "Close") told.stream = this.labels.get(op.value);
    return told;
  }

  /** The user taps the button for the model's choice, on the screen the renderer has drawn. */
  tap({ makeCall, op }) {
    const second = op.tag === "Close" ? `close-${this.labels.get(op.value)}` : op.tag.toLowerCase();
    const wanted = `do-${makeCall ? "call" : "quiet"}-${second}`;
    // A renderer that is behind may not have that button yet. The user taps what is there.
    const key = find(this.screen.root, wanted) ? wanted : "do-quiet-keep";
    const path = find(this.screen.root, key);
    assert.ok(path, `the shown screen has no button ${key}`);
    const behind = this.shown !== this.version;
    const reply = this.exchange({ version: this.shown, path, event: "Tap" });
    this.did = `tap ${key} from screen ${this.shown}`;
    if (reply.error === "stale") {
      this.did += ", refused as stale";
      return "stale tap";
    }
    assert.equal(reply.error, undefined, `the core refused a tap: ${reply.error}`);
    assert.ok(reply.changed, "a tap the core accepted did not change the screen");
    this.misrouted ||= behind;
    return "tap";
  }

  /** The host answers a call, possibly for the second time. */
  answer(picks) {
    const id = picks.id;
    const reply = this.exchange({ result: id, ok: this.instruction(picks) });
    this.did = `answer call ${id} with ${JSON.stringify(this.instruction(picks))}`;
    if (reply.error === "no such call") {
      this.did += ", refused";
      return "answer refused";
    }
    assert.equal(reply.error, undefined, `the core refused an answer: ${reply.error}`);
    this.doubled ||= this.spent.has(id);
    this.asked.delete(id);
    this.spent.add(id);
    return reply.changed ? "answer" : "answer passed";
  }

  /** The host sends an event on a stream, possibly one the app has closed. */
  signal(picks) {
    const id = picks.id;
    const late = this.closed.has(id);
    const reply = this.exchange({ signal: id, value: this.instruction(picks) });
    this.did = `event on stream ${id} with ${JSON.stringify(this.instruction(picks))}`;
    assert.equal(reply.error, undefined, `the core refused a stream event: ${reply.error}`);
    this.leaked ||= late && Boolean(reply.changed);
    if (late) return "late event dropped";
    return reply.changed ? "event" : "event passed";
  }

  /** The renderer applies the next batch on the wire. */
  deliver() {
    const version = this.wire.shift();
    const patches = this.batches.shift();
    assert.ok(patches, "the model delivered a batch the core never sent");
    this.corrupted ||= version !== this.shown + 1;
    for (const patch of patches) this.screen.apply(patch);
    this.shown = version;
    this.did = `deliver batch ${version}`;
    return "deliver";
  }

  /** Stronger than the model's `settled`: with nothing in flight the two trees are equal. */
  checkSettled() {
    if (this.wire.length > 0) return false;
    const truth = JSON.parse(this.core.first_frame());
    this.absorb(truth);
    assert.equal(truth.version, this.shown);
    assert.deepEqual(this.screen.root, readNode(truth.tree), "renderer and core show different screens");
    return true;
  }
}

async function replay(file, counts) {
  const states = JSON.parse(readFileSync(file, "utf8")).states.map(readState);
  const run = new Replay(await loadCore(wasm));
  const actions = [];
  for (const [step, { action, picks, model }] of states.entries()) {
    actions.push(action);
    try {
      if (step === 0) assert.equal(action, "init");
      else if (["tap", "answer", "signal", "deliver"].includes(action)) counts[run[action](picks)] += 1;
      else assert.fail(`the model took an action this replay does not know: ${action}`);
      assert.deepEqual(run.state, model, "the core and the model disagree");
      if (run.checkSettled()) counts.settled += 1;
    } catch (failure) {
      const text = [
        `${file}, step ${step} (${run.did})`,
        `  steps so far: ${actions.join(" ")}`,
        `  model: ${JSON.stringify(model)}`,
        `  core:  ${JSON.stringify(run.state)}`,
        `  ${failure.message.split("\n")[0]}`,
      ].join("\n");
      return { text, model, core: run.state };
    }
    counts.steps += 1;
  }
  counts.calls += run.asked.size + run.spent.size;
  counts.streams += run.open.size + run.closed.size;
  return null;
}

const files = readdirSync(tracesDir).filter((name) => name.endsWith(".itf.json")).sort();
if (files.length === 0) {
  console.error(`no traces in ${tracesDir}`);
  process.exit(1);
}
// Every case a step can meet. A replay that never met one would pass by saying nothing about it.
const kinds = [
  "tap", "stale tap", "answer", "answer passed", "answer refused",
  "event", "event passed", "late event dropped", "deliver", "settled",
];
const counts = { steps: 0, calls: 0, streams: 0, ...Object.fromEntries(kinds.map((kind) => [kind, 0])) };
const disagreements = [];
for (const name of files) {
  const problem = await replay(join(tracesDir, name), counts);
  if (problem) disagreements.push(problem);
}

const summary =
  `${files.length} traces, ${counts.steps} steps agreed, ${counts.calls} calls and ${counts.streams} streams: ` +
  kinds.map((kind) => `${counts[kind]} ${kind}`).join(", ");

if (expected) {
  const first = disagreements[0];
  if (!first) {
    console.error(`replay found no disagreement where one was required (${summary})`);
    process.exit(1);
  }
  if (first.model[expected] !== true || first.core[expected] !== false) {
    console.error(`the replay disagreed, but not because the model set ${expected} and the core did not:\n${first.text}`);
    process.exit(1);
  }
  console.log(`ok   the model set ${expected} and the core refused to, as it must:\n${first.text}`);
} else {
  if (disagreements.length > 0) {
    console.error(`${disagreements.length} of ${files.length} traces disagree with the core. The first:\n${disagreements[0].text}`);
    process.exit(1);
  }
  for (const kind of kinds) {
    if (counts[kind] === 0) {
      console.error(`the traces never exercised: ${kind} (${summary})`);
      process.exit(1);
    }
  }
  console.log(`ok   ${summary}`);
  console.log("replay passed");
}
