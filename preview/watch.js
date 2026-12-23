// Only loaded by `run web --watch`. The old core stays interactive during compilation.
import { loadCore, Screen } from "./tide-preview.js";

// index.html awaits Wasm before it publishes the screen.
if (!window.tide) await new Promise(resolve => window.addEventListener("tide:ready", resolve, { once: true }));
const screen = window.tide;
const notice = document.createElement("div");
notice.setAttribute("role", "alert");
notice.style.cssText = "padding:12px;background:#782828;color:white;white-space:pre-wrap;max-height:25vh;overflow:auto";
notice.hidden = true;
document.body.prepend(notice);

async function watch() {
  let revision = "1";
  for (;;) {
    try {
      const response = await fetch(`/changes?${revision}`);
      if (!response.ok) throw new Error("Preview server unavailable");
      const current = response.headers.get("X-Tide-Revision");
      const error = await response.text();
      if (current === revision) continue;
      revision = current;
      if (error) throw new Error("Build failed. See the terminal for details.");
      const core = await loadCore("app.wasm");
      // Take the snapshot after loading, so even taps during the build survive.
      if (!core.restore(screen.core.snapshot())) {
        throw new Error("Model changed. Undo the change or refresh to start over.");
      }
      const next = new Screen(core, {});
      screen.core = core;
      screen.version = next.version;
      screen.root = next.root;
      if (screen.history) screen.record({ event: "Reload" }, { version: next.version });
      for (const draw of screen.views) draw();
      notice.hidden = true;
    } catch (failure) {
      notice.textContent = failure.message;
      notice.hidden = false;
      await new Promise(resolve => setTimeout(resolve, 200));
    }
  }
}
watch();
