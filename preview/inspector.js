// Only included in a local --inspect build. All runtime values are rendered as text.
export function attach(screen) {
  const panel = document.createElement("aside");
  panel.id = "inspector";
  panel.setAttribute("aria-label", "Tide inspector");
  panel.innerHTML = `
    <div class="tools">
      <strong>Inspector</strong>
      <button id="follow" type="button" aria-pressed="true">Live</button>
      <button id="clear-trace" type="button">Clear</button>
    </div>
    <div class="steps" role="group" aria-label="Recent steps"></div>
    <div class="detail">
      <h2></h2>
      <div class="sections" role="group" aria-label="Step details"></div>
      <pre tabindex="0"></pre>
    </div>`;
  document.body.append(panel);
  const steps = panel.querySelector(".steps");
  const follow = panel.querySelector("#follow");
  const detail = panel.querySelector(".detail");
  const sections = panel.querySelector(".sections");
  const payload = panel.querySelector("pre");
  let selected;
  let section = "Model";

  function label(step) {
    const { event, signal, result } = step.request;
    return step.message || (step.error ? `Refused: ${step.error}` :
      event ?? (signal !== undefined ? `Signal ${signal}` : `Reply ${result}`));
  }

  function show(step) {
    sections.replaceChildren();
    payload.textContent = "";
    payload.hidden = !step;
    detail.scrollTop = 0;
    detail.querySelector("h2").textContent = step ? label(step) : "Waiting for an event";
    if (!step) return;
    const { model, calls, listen, unlisten, patches, request } = step;
    const data = { Model: model, Calls: { calls, listen, unlisten }, Patches: patches, Request: request };
    const counts = { Calls: calls.length + listen.length + unlisten.length, Patches: patches.length };
    function display(key) {
      section = key;
      for (const button of sections.children) button.setAttribute("aria-pressed", String(button.value === key));
      payload.setAttribute("aria-label", `${key} for step ${step.id}`);
      payload.textContent = key === "Model" ? model : JSON.stringify(data[key], null, 2);
    }
    for (const key of Object.keys(data)) {
      const button = document.createElement("button");
      button.type = "button";
      button.value = key;
      button.textContent = key in counts ? `${key} ${counts[key]}` : key;
      button.onclick = () => display(key);
      sections.append(button);
    }
    display(section);
  }

  function select(step) {
    selected = step;
    follow.setAttribute("aria-pressed", String(!step));
    const current = selected ?? screen.history.at(-1);
    for (const button of steps.children) {
      button.setAttribute("aria-pressed", String(button.value === String(current?.id)));
    }
    show(current);
    if (!selected) steps.scrollTop = 0;
  }

  function append(step) {
    const button = document.createElement("button");
    button.type = "button";
    button.value = step.id;
    button.setAttribute("aria-pressed", "false");
    const index = document.createElement("span");
    index.textContent = `#${step.id}`;
    const title = document.createElement("span");
    title.textContent = label(step);
    const counts = document.createElement("span");
    counts.textContent = `v${step.version}`;
    button.append(index, title, counts);
    button.onclick = () => select(step);
    steps.prepend(button);
    if (steps.childElementCount > 100) steps.lastElementChild.remove();
  }

  screen.onRecord = () => {
    append(screen.history.at(-1));
    if (!selected || !screen.history.includes(selected)) select();
  };
  follow.onclick = () => select();
  panel.querySelector("#clear-trace").onclick = () => {
    screen.history.length = 0;
    screen.log.length = 0;
    steps.replaceChildren();
    select();
  };
  screen.history.forEach(append);
  select();
}
