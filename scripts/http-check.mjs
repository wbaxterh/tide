// P-05: drive the actual Wasm app and Fetch module over loopback.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import { once } from "node:events";
import { browserModules, loadCore, Screen } from "../preview/tide-preview.js";

let reports = 0;
const server = createServer(async (req, res) => {
  switch (req.url) {
    case "/reports":
      if (req.headers.accept !== "application/json") return res.writeHead(400).end();
      reports++;
      if (reports === 1) return res.writeHead(503).end();
      if (reports === 2) return res.end("[]");
      return res.end('[{"beach":"Pier","swell":"3 ft"}]');
    case "/echo":
      if (req.method !== "POST" || req.headers["x-test"] !== "bytes") return res.writeHead(400).end();
      return req.pipe(res);
    case "/large": return res.end(Buffer.alloc(1048577));
    case "/slow": return;
    default: res.writeHead(404).end();
  }
});
server.listen(0, "127.0.0.1");
await once(server, "listening");
const origin = `http://127.0.0.1:${server.address().port}`;
const { http } = browserModules();
const args = { method: "GET", timeout: 5000, headers: {} };
function request(path, options = {}) {
  return new Promise(resolve => http.listen("request", { ...args, url: origin + path, ...options }, resolve));
}
try {
  const core = await loadCore(readFileSync(process.argv[2]));
  const screen = new Screen(core, { http: {
    listen(method, input, emit) {
      assert.equal(input.url, "http://127.0.0.1:8765/reports");
      return http.listen(method, { ...input, url: origin + "/reports" }, emit);
    },
  } });
  async function result(pattern) {
    assert.match(screen.outline(), /#loading/);
    await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(Error("No HTTP reply")), 6000);
      const done = () => {
        clearTimeout(timer);
        screen.views.splice(screen.views.indexOf(done), 1);
        resolve();
      };
      screen.views.push(done);
    });
    assert.match(screen.outline(), pattern);
    assert.equal(screen.streams.size, 0);
  }
  await result(/HTTP 503/);
  screen.tap("retry");
  await result(/No reports today/);
  screen.tap("refresh");
  await result(/3 ft/);
  assert.deepEqual(await request("/echo", {
    method: "POST", headers: { "X-Test": "bytes" }, body: "AP8=",
  }), { status: 200, body: "AP8=" });
  assert.deepEqual(await request("/large"), { error: "Response too large" });
  assert.deepEqual(await request("/slow", { timeout: 100 }), { error: "Timeout" });
  const opened = once(server, "request", { signal: AbortSignal.timeout(5000) });
  const stop = http.listen("request", { ...args, url: origin + "/slow" }, () => assert.fail("Cancelled request emitted"));
  const [req] = await opened;
  const closed = once(req.socket, "close", { signal: AbortSignal.timeout(3000) });
  stop();
  await closed;
  console.log("HTTP passed: Wasm retry, empty, refresh, bytes, size limit, timeout and cancellation");
} finally {
  server.close();
  server.closeAllConnections();
}
