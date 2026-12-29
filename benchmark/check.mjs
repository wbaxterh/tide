// V-01. Only the driver knows which framework is running.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadCore, Screen } from "../preview/tide-preview.js";
import React, { act } from "react";
import { create } from "react-test-renderer";

// TS 7 ships a native compiler instead of transpileModule. pilot.py performs
// the strict type check first. Emit each answer once for all its scenarios.
const compiled = new Map();
function transpile(file) {
  if (compiled.has(file)) return compiled.get(file);
  const out = mkdtempSync(join(tmpdir(), "tide-expo-"));
  try {
    const tsc = fileURLToPath(new URL("./node_modules/typescript/bin/tsc", import.meta.url));
    execFileSync(process.execPath, [tsc, "--ignoreConfig", "--noCheck",
      "--module", "commonjs", "--jsx", "react-jsx", "--target", "es2022",
      "--outDir", out, file]);
    const code = readFileSync(join(out, "App.js"), "utf8");
    compiled.set(file, code);
    return code;
  } finally {
    rmSync(out, { recursive: true, force: true });
  }
}

async function tide(file, store) {
  const storage = {
    call(method, args, reply) {
      if (method === "get") reply(store.get(args.key) ?? null);
      else if (method === "set") {
        assert.equal(typeof args.value, "string");
        store.set(args.key, args.value);
        reply(null);
      } else throw Error(`Unexpected storage.${method}`);
    },
  };
  const screen = new Screen(await loadCore(readFileSync(file)), store ? { storage } : {});
  await Promise.resolve();
  function find(id, node = screen.root) {
    if (node.key === id) return node;
    for (const child of node.children) {
      const match = find(id, child);
      if (match) return match;
    }
  }
  return {
    exists: id => !!find(id),
    read(id) {
      const node = find(id);
      return node?.kind === "TextField" ? node.props.value : node?.props.text;
    },
    type: (value, id = "draft") => screen.type(id, value),
    tap: id => screen.tap(id),
  };
}

// React runs real hooks and reconciliation. Native controls are host stand-ins.
async function expo(file, store) {
  globalThis.IS_REACT_ACT_ENVIRONMENT = true;
  const native = {
    View: "View", ScrollView: "ScrollView", Text: "Text", Button: "Button",
    Pressable: "Pressable", useColorScheme: () => "light",
    TextInput: "TextInput", StyleSheet: { create: styles => styles },
  };
  const outputText = transpile(file);
  const exports = {};
  const modules = new Map([
    ["react", React], ["react-native", native],
    ["react/jsx-runtime", await import("react/jsx-runtime")],
  ]);
  if (store) modules.set("./storage", {
    async getItem(key) { return store.get(key) ?? null; },
    async setItem(key, value) {
      assert.equal(typeof value, "string");
      store.set(key, value);
    },
  });
  new Function("exports", "require", outputText)(exports, name => {
    if (!modules.has(name)) throw Error(`Unexpected import ${name}`);
    return modules.get(name);
  });
  let tree;
  await act(async () => { tree = create(React.createElement(exports.default)); });
  function find(id) {
    const matches = tree.root.findAll(n => typeof n.type === "string" && n.props.testID === id);
    assert.ok(matches.length <= 1, `duplicate ${id}`);
    return matches[0];
  }
  return {
    exists: id => !!find(id),
    read(id) {
      const n = find(id);
      return n?.type === "TextInput" ? n.props.value : n?.children.join("");
    },
    type: (value, id = "draft") => act(() => { find(id).props.onChangeText(value); }),
    close: () => act(() => { tree.unmount(); }),
    tap: id => act(() => {
      const button = find(id);
      assert.ok(["Button", "Pressable"].includes(button?.type), id);
      if (!button.props.disabled) button.props.onPress();
    }),
  };
}

const cases = {
  async creation({ add, read }) {
    read("progress", "0/0");
    await add("   ");
    read("progress", "0/0");
    await add("  Walk ");
    read("draft", "");
    read("row:Walk", "Walk | open | 0");
    await add("Walk");
    read("progress", "0/1");
  },
  async filters({ add, tap, read, visible }) {
    await add("Read");
    await add("Swim");
    await tap("toggle:Swim");
    await tap("done");
    visible("Read", false);
    read("row:Swim", "Swim | done | 1");
    read("progress", "1/2");
    await tap("open");
    visible("Swim", false);
    await tap("toggle:Read");
    visible("Read", false);
    await tap("all");
    visible("Read", true);
    visible("Swim", true);
    read("progress", "2/2");
  },
  async streak({ add, tap, read }) {
    await add("Run");
    await tap("toggle:Run");
    await tap("next");
    read("progress", "0/1");
    read("row:Run", "Run | open | 1");
    await tap("toggle:Run");
    read("row:Run", "Run | done | 2");
    await tap("toggle:Run");
    read("row:Run", "Run | open | 1");
    await tap("next");
    read("row:Run", "Run | open | 0");
    await tap("toggle:Run");
    read("row:Run", "Run | done | 1");
  },
  async deletion({ add, tap, read, visible }) {
    await add("Art");
    await add("art");
    await tap("toggle:Art");
    await tap("delete:Art");
    visible("Art", false);
    visible("art", true);
    read("progress", "0/1");
    await add("Art");
    read("row:Art", "Art | open | 0");
  },
};

const [, , arm, file, stage, previous, step] = process.argv;
const results = {};
const tests = stage ? (await import("./finance/check.mjs")).cases(stage, Number(step)) : cases;
for (const [name, test] of Object.entries(tests)) {
  try {
    const mount = ({ tide, expo })[arm];
    if (stage) {
      await test(mount, file, previous);
      results[name] = true;
      continue;
    }
    const ui = await mount(file);
    await test({
      tap: ui.tap,
      async add(value) { await ui.type(value); await ui.tap("add"); },
      read(id, expected) { assert.equal(ui.read(id), expected, id); },
      visible(name, expected) {
        for (const prefix of ["row", "toggle", "delete"]) {
          const id = `${prefix}:${name}`;
          assert.equal(ui.exists(id), expected, id);
        }
      },
    });
    results[name] = true;
  } catch (e) {
    results[name] = String(e);
    process.exitCode = 1;
  }
}
console.log(JSON.stringify(results));
