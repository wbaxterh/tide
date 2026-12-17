// C-06: real Chromium layout and decoding, controlled network replies.
(async () => {
  const { mount } = await import("./tide-preview.js");
  const host = document.createElement("div");
  document.body.append(host);
  const screen = { views: [] };
  const original = window.fetch;
  let downloads = 0, slow;
  window.fetch = (url, options) => {
    downloads++;
    if (url.pathname === "/slow") {
      slow = options.signal;
      return new Promise((_, reject) => slow.addEventListener("abort", () => reject(slow.reason)));
    }
    if (url.pathname === "/bad") return Promise.resolve(new Response("invalid"));
    return original("images/pier.png");
  };
  function draw(url, fit = "cover") {
    screen.root = { kind: "Image", children: [], props: {
      url, label: "Pier", height: 80, fit, placeholder: "Waiting", fallback: "Offline",
    } };
    if (!screen.views.length) mount(screen, host);
    else screen.views[0]();
  }
  async function expect(test, reason) {
    const deadline = performance.now() + 4000;
    while (!test()) {
      if (performance.now() > deadline) throw Error(reason);
      await new Promise(resolve => setTimeout(resolve, 10));
    }
  }
  try {
    draw("https://example.org/slow");
    draw("https://example.org/slow");
    if (downloads !== 1 || host.textContent !== "Waiting") throw Error("restarted on redraw");
    draw("asset:pier.png", "contain");
    if (!slow.aborted) throw Error("did not cancel replaced image");
    await expect(() => host.querySelector("img")?.style.objectFit === "contain", "bundle");
    draw("https://example.org/bad");
    await expect(() => host.textContent === "Offline", "malformed data");
    draw("asset:../pier.png");
    await expect(() => host.textContent === "Offline", "invalid asset path");
    for (const fit of ["cover", "fill"]) {
      draw("https://example.org/pier.png", fit);
      await expect(() => host.querySelector("img")?.style.objectFit === fit, fit);
      if (host.firstChild.getAttribute("aria-label") !== "Pier" ||
          host.firstChild.offsetHeight !== 80) throw Error("label or frame");
    }
    if (downloads !== 3) throw Error(`expected three downloads, got ${downloads}`);
    return "ok   C-06 bundle, placeholder, cancellation, error, fit, label and cache";
  } finally {
    window.fetch = original;
    host.remove();
  }
})()
