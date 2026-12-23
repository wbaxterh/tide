// T-09: observe the real Budget core, including the launch call and asynchronous reply.
(() => {
  const check = (condition, what) => {
    if (!condition) throw new Error(`Inspector: ${what}`);
  };
  const panel = document.getElementById("inspector");
  const payload = () => panel.querySelector("pre").textContent;
  const click = selector => panel.querySelector(selector).click();
  const [launch, loaded] = tide.history;
  check(launch.calls[0].name === "storage.get" && launch.model.includes("loading: true"), "launch");
  check(loaded.message.startsWith("Loaded(") && loaded.request.result === launch.calls[0].id &&
    loaded.model.includes("loading: false"), "storage reply");
  tide.type("name", "<b>Board</b>");
  const edit = tide.history.at(-1);
  check(edit.message === 'Name("<b>Board</b>")' && !panel.querySelector("b"), "message rendered as text");
  click(".steps button");
  const before = payload();
  tide.tap("save");
  check(payload() === before && before.includes('initial: "Groceries"'), "pinned edit");
  click("#follow");
  check(payload().includes('initial: "<b>Board</b>"') && tide.history.at(-1).message === "Save", "live model");
  click('.sections [value="Calls"]');
  check(JSON.parse(payload()).calls[0].name === "storage.set", "save call");
  click('.sections [value="Patches"]');
  check(JSON.parse(payload()).some(([kind]) => kind === "SetProp"), "screen changes");
  click('.sections [value="Request"]');
  check(JSON.parse(payload()).event === "Tap", "request");
  for (let i = 0; i < 101; i++) tide.type("name", `Item ${i}`);
  check(tide.history.length === 100 && panel.querySelectorAll(".steps button").length === 100, "bounded history");
  click("#clear-trace");
  check(!tide.history.length && !tide.log.length && !payload(), "clear history");
  for (const skin of ["ios", "android"]) {
    check(document.querySelector(`#${skin} input[data-key=name]`).value === "Item 100", `keep ${skin} draft`);
  }
  // T-15: rotating a populated form must not reset the draft or create a message.
  const orientation = document.querySelector('#devices [name="orientation"]');
  orientation.value = "landscape";
  orientation.dispatchEvent(new Event("change", { bubbles: true }));
  for (const skin of ["ios", "android"]) {
    check(document.querySelector(`#${skin} input[data-key=name]`).value === "Item 100", `rotate ${skin} draft`);
  }
  check(!tide.history.length, "rotation should not dispatch a message");
  return "ok   T-09 typed messages, model history, calls, patches, pin, follow and clear";
})()
