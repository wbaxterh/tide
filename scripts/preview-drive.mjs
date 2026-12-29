// Drives the preview without a window (spec T-20): taps nodes by key, types into fields, prints the
// screen as text, and saves a picture of each skin. An agent can check its work
// with this and no emulator. The clock is stopped, so every run gives the same screen.
// Usage: node scripts/preview-drive.mjs [--tap key,key,...] [--shots directory]
//          [--theme dark] [--app gallery] [--site directory]
// In --tap, key=text types the text into the field with that key: --tap draft=Milk,add
// Without --site the preview is built first, from examples/sudoku or the example --app names. Needs Chrome: set CHROME to its path
// if it is not on PATH as google-chrome, chromium or chrome.
import { execFileSync, spawn, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { dirname, extname, join, normalize, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const options = { tap: "", shots: "", theme: "light", site: "", app: "sudoku", checkImages: "", checkProgress: "", checkWatch: "", checkInspector: "", checkDevices: "",
  ios: "", android: "", orientation: "", text: "", locale: "", dir: "" };
for (let i = 2; i < process.argv.length; i += 2) {
  const name = process.argv[i].replace(/^--/, "");
  if (!Object.hasOwn(options, name) || process.argv[i + 1] === undefined) {
    console.error(`usage: node scripts/preview-drive.mjs [--tap key,key] [--shots directory] [--theme dark] [--app gallery] [--site directory] [--ios se] [--android compact] [--orientation landscape] [--text 150] [--locale ar-EG] [--dir rtl]`);
    process.exit(2);
  }
  options[name] = process.argv[i + 1];
}

if (typeof WebSocket !== "function") {
  console.error("preview-drive needs Node 22 or later");
  process.exit(2);
}

const work = mkdtempSync(join(tmpdir(), "tide-drive-"));
let chrome, server;
const tidy = async () => {
  server?.close();
  // Chrome writes to its profile until it is gone, so wait for it before removing the folder.
  if (chrome && chrome.exitCode === null) {
    const gone = new Promise((exited) => chrome.once("exit", exited));
    chrome.kill();
    await gone;
  }
  // Chrome's helpers can outlive it and still be writing. A folder left in the system's
  // temporary directory is not a reason to fail a run whose checks have all been made.
  try {
    rmSync(work, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
  } catch (error) {
    console.error(`left ${work} behind: ${error.code}`);
  }
};
const fail = async (message) => {
  console.error(message);
  await tidy();
  process.exit(1);
};

let site = options.site && resolve(options.site);
if (!site) {
  site = join(work, "site");
  execFileSync(join(root, "scripts/preview-build.sh"), [site, options.app], { stdio: ["ignore", "ignore", "inherit"] });
}

const types = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".wasm": "application/wasm", ".woff2": "font/woff2" };
server = createServer((request, response) => {
  const path = normalize(join(site, new URL(request.url, "http://x").pathname));
  if (!path.startsWith(site) || !existsSync(path)) return response.writeHead(404).end();
  response.writeHead(200, { "content-type": types[extname(path)] ?? "application/octet-stream" }).end(readFileSync(path));
});
await new Promise((listening) => server.listen(0, "127.0.0.1", listening));

const binary = [process.env.CHROME, "google-chrome", "chromium", "chromium-browser", "chrome",
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"]
  .find((name) => name && spawnSync(name, ["--version"]).status === 0);
if (!binary) await fail("no Chrome found: set CHROME to its path");

// A new profile every run: a used one would bring back the last saved game.
const profile = join(work, "profile");
chrome = spawn(binary, ["--headless=new", "--no-sandbox", "--disable-gpu", "--hide-scrollbars",
  "--remote-debugging-port=0", `--user-data-dir=${profile}`, "about:blank"], { stdio: "ignore" });
const until = async (what, ready) => {
  // Half a minute: Chrome can take a while to start on a busy machine.
  for (let tries = 0; tries < 600; tries++) {
    const value = await ready();
    if (value) return value;
    await new Promise((later) => setTimeout(later, 50));
  }
  await fail(`timed out waiting for ${what}`);
};
const port = await until("Chrome to start", () => {
  const file = join(profile, "DevToolsActivePort");
  return existsSync(file) && readFileSync(file, "utf8").split("\n")[0];
});
const pages = await until("a page", async () => {
  const list = await fetch(`http://127.0.0.1:${port}/json/list`).then((reply) => reply.json()).catch(() => []);
  return list.filter((target) => target.type === "page").length && list;
});
const socket = new WebSocket(pages.find((target) => target.type === "page").webSocketDebuggerUrl);
await new Promise((open) => socket.addEventListener("open", open));
const waiting = new Map();
let sent = 0;
socket.addEventListener("message", (event) => {
  const message = JSON.parse(event.data);
  if (!Number.isSafeInteger(message.id) || !waiting.has(message.id)) return;
  const pending = waiting.get(message.id);
  waiting.delete(message.id);
  pending.resolve(message);
});
const ask = (method, params = {}) => new Promise((done) => {
  waiting.set(++sent, { resolve: done });
  socket.send(JSON.stringify({ id: sent, method, params }));
});
const command = async (method, params) => {
  const message = await ask(method, params);
  if (message.error) await fail(`${method}: ${message.error.message}`);
  return message.result;
};
/** Runs an expression in the page and returns its value. A throw in the page ends the run. */
const page = async (expression) => {
  const { result, exceptionDetails } = await command("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true });
  if (exceptionDetails) await fail(exceptionDetails.exception?.description ?? exceptionDetails.text);
  return result.value;
};

// Tall enough that both phones are drawn at full size, wide enough for them side by side.
await command("Emulation.setDeviceMetricsOverride", { width: 1100, height: 1100, deviceScaleFactor: 2, mobile: false });
const origin = options.checkWatch || options.checkInspector || `http://127.0.0.1:${server.address().port}/`;
const settings = new URLSearchParams({ still: "", theme: options.theme });
const deviceKeys = ["ios", "android", "orientation", "text", "locale", "dir"];
for (const key of deviceKeys) if (options[key]) settings.set(key, options[key]);
await command("Page.navigate", { url: `${origin}index.html?${settings}` });
// While the page is still loading a question to it can fail. That is not yet an error.
await until("the preview to load", async () => {
  const reply = await ask("Runtime.evaluate", { expression: `document.body?.dataset.ready === "true"`, returnByValue: true });
  return reply.result?.result?.value === true;
});

for (const key of deviceKeys) {
  if (options[key] && options[key] !== await page(`document.querySelector('#devices [name=${key}]')?.value`)) {
    await fail(`unsupported --${key} ${options[key]}`);
  }
}
if (options.checkDevices) {
  console.log(await page(readFileSync(join(root, "scripts/device-check.js"), "utf8")));
}
if (options.checkInspector) {
  console.log(await page(readFileSync(join(root, "scripts/inspector-check.js"), "utf8")));
}
if (options.checkWatch) {
  // T-17: only edit a disposable copy of the unmodified starter from cli-check.py.
  if (!/^check[a-f0-9]{8}$/.test(options.app) || site !== join(root, "examples", options.app)) {
    await fail("expected a disposable CLI check directory");
  }
  const source = join(site, "app.mbt");
  const original = readFileSync(source, "utf8");
  const template = readFileSync(join(root, "scripts/starter/app.mbt.in"), "utf8");
  if (original !== template.replace("{{title}}", options.app[0].toUpperCase() + options.app.slice(1))) {
    await fail("expected a fresh starter");
  }
  const both = (text) => page(`["ios","android"].every(id => document.getElementById(id).innerText.includes(${JSON.stringify(text)}))`);
  await page(`tide.tap("add"); tide.tap("add"); window.before = tide.core; true`);
  const times = [];
  for (let i = 1; i <= 3; i++) {
    const label = `Water goal ${i}`;
    const start = performance.now();
    writeFileSync(source, original.replace("Daily water tracker", label));
    await until(label, () => both(label));
    await page("new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve(true))))");
    times.push(Math.round(performance.now() - start));
    if (!await both("2 of 8 glasses") || !await page("!!window.before && window.before !== tide.core")) {
      await fail("reload lost state or did not replace the core");
    }
  }
  writeFileSync(source, original + "\ninvalid syntax\n");
  await until("compile error", () => page(`!!document.querySelector('[role=alert]:not([hidden])')`));
  await page(`tide.tap("add"); true`);
  if (!await both("3 of 8 glasses")) await fail("old core stopped during a build error");
  writeFileSync(source, original.replace("count + 1", "count + 2"));
  await until("recovery", () => both("Daily water tracker"));
  await page(`tide.tap("add"); true`);
  if (!await both("5 of 8 glasses")) await fail("updated code did not resume the latest state");
  writeFileSync(source, `pub type Model = String
///|
pub type Msg = Unit
///|
pub let app : @tide.App[Model, Msg] = {
  init: "empty",
  update: fn(value, _) { value },
  view: fn(value) { @tide.text(value) },
}
`);
  await until("incompatible model warning", () => page(`document.body.innerText.includes("Model changed")`));
  await page(`tide.tap("add"); true`);
  if (!await both("7 of 8 glasses")) await fail("incompatible model replaced running core");
  writeFileSync(source, original);
  await until("compatible model", () => page(`!document.querySelector('[role=alert]:not([hidden])')`));
  if (!await both("7 of 8 glasses")) await fail("model lost during recovery");
  console.log(`T-17 save to both skins and two animation frames: ${times.join(", ")} ms`);
  if (Math.max(...times) >= 1000) await fail("T-17 missed the one-second budget");
}
if (options.checkImages) {
  console.log(await page(readFileSync(join(root, "scripts/image-check.js"), "utf8")));
}
if (options.checkProgress) {
  const check = readFileSync(join(root, "scripts/progress-check.js"), "utf8");
  for (const value of ["no-preference", "reduce"]) {
    await command("Emulation.setEmulatedMedia", { features: [{ name: "prefers-reduced-motion", value }] });
    console.log(await page(`(${check})(${JSON.stringify(value)})`));
  }
  await command("Emulation.setEmulatedMedia", { features: [] });
}
// Send CLI text as DevTools argument values, separate from the function source.
for (const step of options.tap.split(",").filter(Boolean)) {
  const typed = step.indexOf("=");
  const values = typed < 0 ? [step] : [step.slice(0, typed), step.slice(typed + 1)];
  const { result } = await command("Runtime.evaluate", { expression: "tide" });
  const { exceptionDetails } = await command("Runtime.callFunctionOn", {
    objectId: result.objectId,
    functionDeclaration: `async function(key, text) {
      if (text === undefined) this.tap(key);
      else this.type(key, text);
      await new Promise((settled) => setTimeout(settled));
    }`,
    arguments: values.map(value => ({ value })),
    awaitPromise: true,
  });
  await command("Runtime.releaseObject", { objectId: result.objectId });
  if (exceptionDetails) await fail(exceptionDetails.exception?.description ?? exceptionDetails.text);
}
const refused = await page(`tide.log.filter((entry) => entry.reply.error).map((entry) => JSON.stringify(entry))`);
console.log(await page(`tide.outline()`));

if (options.shots) {
  const shots = resolve(options.shots);
  mkdirSync(shots, { recursive: true });
  for (const skin of ["ios", "android"]) {
    const [x, y, width, height] = await page(`(() => { const box = document.querySelector(".phone.${skin}").getBoundingClientRect(); return [box.x, box.y, box.width, box.height]; })()`);
    const { data } = await command("Page.captureScreenshot", { format: "png", captureBeyondViewport: true, clip: { x, y, width, height, scale: 1 } });
    writeFileSync(join(shots, `${skin}.png`), Buffer.from(data, "base64"));
    console.error(`saved ${join(shots, `${skin}.png`)}`);
  }
}
if (refused.length) await fail(`the core refused ${refused.length} events:\n${refused.join("\n")}`);
await tidy();
