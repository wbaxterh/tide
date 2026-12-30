// Conformance check for the browser renderer (spec V-04, T-05).
// Runs the Sudoku core as Wasm, drives it the way the preview page does, and
// requires the renderer's patched tree to equal the core's own screen.
// Usage: node scripts/preview-check.mjs path/to/sudoku.wasm path/to/gallery.wasm
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { loadCore, readNode, Screen } from "../preview/tide-preview.js";

const core = await loadCore(readFileSync(process.argv[2]));

// Stand-ins for the phone: storage in memory, a clock and app state fired by hand.
const stored = new Map();
const streams = {};
const modules = {
  storage: {
    call(method, args, reply) {
      if (method === "get") reply(stored.get(args.key) ?? null);
      else reply(void stored.set(args.key, args.value) ?? null);
    },
  },
  clock: { listen: (method, args, emit) => ((streams.clock = emit), () => delete streams.clock) },
  app: { listen: (method, args, emit) => ((streams.app = emit), () => delete streams.app) },
};

const screen = new Screen(core, modules);
await new Promise((done) => setTimeout(done)); // let the storage answer arrive

const text = (key) => screen.outline().split("\n").find((line) => line.includes(`#${key} `)) ?? "";
const step = (what) => console.log("ok  ", what);

assert.match(text("status"), /"41 to go"/);
step("first screen: 41 to go");

screen.tap("level-Hard");
assert.match(text("status"), /"53 to go"/);
assert.match(stored.get("game"), /"difficulty":"Hard"/);
step("a tap changed the level and the game was saved through a call");

streams.clock(null);
streams.clock(null);
assert.match(text("clock"), /"0:02"/);
step("a stream reached the core: 0:02");

streams.app("background");
assert.equal(streams.clock, undefined);
streams.app("active");
assert.equal(typeof streams.clock, "function");
step("the clock stream closed in the background and reopened in front");

// A long walk: every patch kind the Sudoku view can produce.
const walk = ["cell-0", "digit-7", "digit-2", "cell-4", "digit-3", "erase", "undo", "cell-2", "digit-9", "new-game", "level-Easy", "cell-80", "digit-1"];
for (const key of walk) screen.tap(key);
assert.equal(screen.log.filter((entry) => entry.reply.error).length, 0);
step(`${walk.length} more taps, none refused`);

// The contract: patches applied by this renderer rebuild exactly the core's screen.
const truth = JSON.parse(core.first_frame());
assert.equal(screen.version, truth.version);
assert.deepEqual(screen.root, readNode(truth.tree));
step(`renderer tree equals the core's tree at version ${truth.version}`);

// I-07: the first character moves the field, the second edit uses its new path.
const galleryCore = await loadCore(readFileSync(process.argv[3]));
const gallery = new Screen(galleryCore, {});
const field = gallery.root.children.find(child => child.key === "name");
const start = gallery.root.children.indexOf(field);
assert.ok(start > 0);
gallery.type("name", "W");
assert.equal(gallery.root.children[start - 1], field);
assert.equal(field.props.value, "W");
gallery.type("name", "Wes");
assert.deepEqual(gallery.log[1].request.path, [start - 1]);
assert.equal(field.props.value, "Wes");
gallery.type("name", "");
assert.equal(gallery.root.children[start], field);
assert.deepEqual(gallery.root, readNode(JSON.parse(galleryCore.first_frame()).tree));
step("I-07 retained the field through two moves and routed input at its new index");
console.log("preview check passed");
