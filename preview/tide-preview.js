// Tide preview: runs an app's real core, compiled to Wasm, and draws its
// screen in an iOS skin and an Android skin. This is a third renderer. It
// speaks the same two-function JSON protocol as the native ones.

/** Loads a core built with `moon build --target wasm-gc`, from a URL or from its bytes. */
export async function loadCore(source) {
  const options = { builtins: ["js-string"] };
  const bytes = typeof source === "string" ? await (await fetch(source)).arrayBuffer() : source;
  const module = await WebAssembly.compile(bytes, options);
  // MoonBit imports its string constants from a module named "_", each under its own text.
  const constants = {};
  for (const item of WebAssembly.Module.imports(module)) {
    if (item.module === "_") constants[item.name] = item.name;
  }
  const instance = await WebAssembly.instantiate(module, { _: constants }, options);
  return instance.exports;
}

/** Browser twins of the native modules. Same names, same arguments, same answers. */
export function browserModules(namespace = "tide") {
  return {
    permission: {
      call(_method, _args, reply) { reply("unavailable"); },
    },
    http: {
      listen(method, args, emit) {
        const controller = new AbortController();
        let stopped = false;
        const timer = setTimeout(() => controller.abort(), args.timeout);
        async function request() {
          const url = new URL(args.url);
          if (method !== "request" || (url.protocol !== "https:" && !(url.protocol === "http:" && url.hostname === "127.0.0.1")) ||
              !["GET", "POST", "PUT", "PATCH", "DELETE"].includes(args.method) ||
              (args.method === "GET" && args.body != null)) return { error: "Invalid request" };
          const response = await fetch(url, {
            method: args.method, headers: args.headers, credentials: "omit",
            body: args.body == null ? undefined : Uint8Array.from(atob(args.body), c => c.charCodeAt(0)),
            signal: controller.signal, redirect: "error", cache: "no-store",
          });
          if (!response.ok) {
            await response.body?.cancel();
            return { status: response.status };
          }
          const reader = response.body?.getReader();
          let body = "";
          while (reader) {
            const { done, value } = await reader.read();
            if (done) break;
            if (body.length + value.length > 1048576) {
              await reader.cancel();
              return { error: "Response too large" };
            }
            for (let i = 0; i < value.length; i += 8192) {
              body += String.fromCharCode(...value.subarray(i, i + 8192));
            }
          }
          return { status: response.status, body: btoa(body) };
        }
        request().catch(() => ({ error: controller.signal.aborted ? "Timeout" : "Network error" }))
          .then(result => {
            clearTimeout(timer);
            if (!stopped) emit(result);
          });
        return () => { stopped = true; clearTimeout(timer); controller.abort(); };
      },
    },
    storage: {
      call(method, args, reply) {
        const key = `${namespace}:${args.key}`;
        if (method === "get") reply(localStorage.getItem(key));
        else if (method === "set") reply(void localStorage.setItem(key, args.value) ?? null);
        else if (method === "remove") reply(void localStorage.removeItem(key) ?? null);
        else throw new Error(`storage has no method ${method}`);
      },
    },
    clock: {
      call(method, args, reply) {
        if (method !== "after") throw new Error(`clock has no method ${method}`);
        setTimeout(() => reply(null), args.ms);
      },
      listen(method, args, emit) {
        if (method !== "every") throw new Error(`clock has no stream ${method}`);
        const timer = setInterval(() => emit(null), Math.max(1, args.ms));
        return () => clearInterval(timer);
      },
    },
    app: {
      listen(method, args, emit) {
        if (method !== "state") throw new Error(`app has no stream ${method}`);
        const changed = () => emit(document.hidden ? "background" : "active");
        // The page can also say so itself: the preview's "Send to background" button does.
        const told = (event) => emit(event.detail);
        document.addEventListener("visibilitychange", changed);
        addEventListener("tide:app-state", told);
        return () => {
          document.removeEventListener("visibilitychange", changed);
          removeEventListener("tide:app-state", told);
        };
      },
    },
  };
}

/** The renderer's copy of the screen. It changes only by applying patches from the core. */
export class Screen {
  constructor(core, modules) {
    this.core = core;
    this.modules = modules;
    this.streams = new Map();
    this.views = [];
    this.log = [];
    const frame = JSON.parse(core.first_frame());
    this.version = frame.version;
    this.root = readNode(frame.tree);
    if (core.inspect_model) {
      this.history = [];
      this.sequence = 0;
      this.record({ event: "Launch" }, frame);
    }
    this.run(frame);
  }

  // Capture before running effects: even a fast reply gets its own separate model.
  record(request, reply) {
    const { version, patches = [], calls = [], listen = [], unlisten = [], error } = reply;
    this.history.push({
      id: ++this.sequence, request, version, patches, calls, listen, unlisten, error,
      message: this.core.take_message(), model: this.core.inspect_model(),
    });
    if (this.history.length > 100) this.history.shift();
    this.onRecord?.();
  }

  send(path, event, extra = {}) {
    this.exchange({ version: this.version, path, event, ...extra });
  }

  exchange(request) {
    const reply = JSON.parse(this.core.handle(JSON.stringify(request)));
    this.log.push({ request, reply });
    if (this.history) {
      if (this.log.length > 100) this.log.shift();
      this.record(request, reply);
    }
    this.version = reply.version;
    if (reply.error) console.warn("Tide refused:", reply.error, request);
    else for (const patch of reply.patches) this.apply(patch);
    this.run(reply);
    for (const view of this.views) view();
  }

  run(message) {
    for (const stream of message.listen ?? []) {
      const [module, method] = split(stream.name);
      try {
        const stop = this.modules[module].listen(method, stream.args, (value) => {
          if (this.streams.has(stream.id)) this.exchange({ signal: stream.id, value });
        });
        this.streams.set(stream.id, stop);
      } catch (failure) {
        console.warn(`${stream.name} would not start`, failure);
      }
    }
    for (const id of message.unlisten ?? []) {
      this.streams.get(id)?.();
      this.streams.delete(id);
    }
    for (const call of message.calls ?? []) {
      const [module, method] = split(call.name);
      let answered = false;
      const answer = (result) => {
        if (!call.reply || answered) return;
        answered = true;
        // Answers arrive after the current exchange, as they do from a phone.
        queueMicrotask(() => this.exchange({ result: call.id, ...result }));
      };
      try {
        this.modules[module].call(method, call.args, (value) => answer({ ok: value ?? null }));
      } catch (failure) {
        console.warn(`${call.name} failed`, failure);
        answer({ error: String(failure.message ?? failure) });
      }
    }
  }

  apply([kind, body]) {
    const at = (path) => path.reduce((node, index) => node.children[index], this.root);
    const path = body.path;
    if (kind === "Replace") {
      const element = readNode(body.element);
      if (path.length === 0) this.root = element;
      else at(path.slice(0, -1)).children[path.at(-1)] = element;
    } else if (kind === "SetProp") at(path).props[body.name] = body.value[1];
    else if (kind === "RemoveProp") delete at(path).props[body.name];
    else if (kind === "SetEvents") at(path).events = body.events;
    else if (kind === "Insert") at(path).children.splice(body.index, 0, readNode(body.element));
    else if (kind === "Remove") at(path).children.splice(body.index, 1);
    else if (kind === "Reorder") {
      const parent = at(path);
      parent.children = body.order.map(index => parent.children[index]);
    }
  }

  /** The screen as indented text, the same shape `outline()` gives in tests. */
  outline(node = this.root, depth = 0) {
    const key = node.key ? ` #${node.key}` : "";
    const text = node.props.text !== undefined ? ` "${node.props.text}"` : "";
    const line = `${"  ".repeat(depth)}${node.kind}${key}${text}`;
    return [line, ...node.children.map((child) => this.outline(child, depth + 1))].join("\n");
  }

  /** Taps the node with this key, as a test or an agent would. */
  tap(key) {
    const path = find(this.root, key);
    if (!path) throw new Error(`no node has key ${key}`);
    this.send(path, "Tap");
  }

  /** Types this text into the field with this key, in place of what it held. */
  type(key, text) {
    const path = find(this.root, key);
    if (!path) throw new Error(`no node has key ${key}`);
    this.send(path, "Input", { text });
  }
}

function split(name) {
  const dot = name.indexOf(".");
  return [name.slice(0, dot), name.slice(dot + 1)];
}

function find(node, key, path = []) {
  if (node.key === key) return path;
  for (const [index, child] of node.children.entries()) {
    const found = find(child, key, [...path, index]);
    if (found) return found;
  }
  return null;
}

export function readNode(json) {
  const props = {};
  for (const [name, value] of Object.entries(json.props)) props[name] = value[1];
  return { kind: json.kind, key: json.key ?? null, props, events: json.events, children: json.children.map(readNode) };
}

const rgb = n => `#${Number(n).toString(16).padStart(6, "0")}`;
// Keys are sibling-local. Two different rows can both contain a field
// named "title", so restore editing by retained node, not key or path.
const fieldNodes = new WeakMap();

/** Draws `screen` into `container` and keeps it current. Skins are CSS: see tide-preview.css. */
export function mount(screen, container) {
  let returnKey;
  let returnScroll;
  let previousDepth;
  const draw = () => {
    // The screen scrolls, unless the app gave the scrolling to a list that fills: then it is fixed.
    const root = screen.root;
    const display = container.closest(".display") ?? container;
    const page = root.props.inset !== undefined;
    const depth = root.props.depth ?? (root.props.backKey !== undefined ? 1 : 0);
    if (previousDepth !== depth) container.scrollTop = 0;
    previousDepth = depth;
    display.classList.toggle("t-theme", page);
    for (const [token, name] of Object.entries({ Background: "bg", Ink: "label", Muted: "muted" })) {
      if (page) {
        const light = rgb(root.props[`light${token}`]);
        const dark = rgb(root.props[`dark${token}`]);
        display.style.setProperty(`--${name}`, `light-dark(${light}, ${dark})`);
      } else display.style.removeProperty(`--${name}`);
    }
    container.style.padding = page ? `${root.props.inset}px` : "";
    container.style.setProperty("--card-pad", `${root.props.inset ?? 16}px`);
    container.style.setProperty("--scale-type", root.props.typeScale ?? 1);
    container.classList.toggle("fixed", root.kind === "Column" && root.children.some((child) => child.kind === "List" && child.props.fill));
    // A controlled edit replaces the DOM. Keep the caret in this skin only.
    const active = document.activeElement;
    const hadFocus = container.contains(active);
    const editing = hadFocus && active.matches("input.t-field");
    const oldImages = container.querySelectorAll(".t-image");
    container.replaceChildren(render(root, [], screen, false, container.id));
    for (const old of oldImages) old.release?.();
    const dialog = container.querySelector(".t-dialog");
    if (dialog) {
      returnScroll ??= container.scrollTop;
      container.scrollTop = 0;
      for (const sibling of dialog.parentElement.children) sibling.inert = sibling !== dialog;
      if (hadFocus) {
        returnKey = active.dataset.key;
        dialog.querySelector("button").focus({ preventScroll: true });
      }
    } else if (returnScroll !== undefined) {
      container.scrollTop = returnScroll;
      if (returnKey) container.querySelector(`[data-key="${CSS.escape(returnKey)}"]`)?.focus({ preventScroll: true });
      returnKey = undefined;
      returnScroll = undefined;
    } else if (editing) {
      const next = [...container.querySelectorAll("input.t-field")].find(input =>
        fieldNodes.get(input) === fieldNodes.get(active));
      if (next && !next.disabled) {
        next.focus({ preventScroll: true });
        next.setSelectionRange(active.selectionStart, active.selectionEnd);
      }
    }
  };
  screen.views.push(draw);
  draw();
}

// Keep pending downloads across DOM rebuilds. Only the last departing view cancels.
const pendingImages = new Map();
const pictures = new Map();
function picture(box, props) {
  const { url, label, placeholder, fallback, height, fit } = props;
  box.setAttribute("role", "img");
  box.setAttribute("aria-label", label);
  if (!url) {
    box.textContent = label;
    return;
  }
  box.style.height = `${height}px`;
  const status = text => {
    box.textContent = text;
    box.setAttribute("aria-description", text);
  };
  status(placeholder);
  const show = src => {
    if (!src) return status(fallback);
    const img = document.createElement("img");
    img.alt = "";
    img.style.objectFit = fit;
    img.onload = () => {
      if (!box.isConnected) return;
      if (img.naturalWidth > 4096 || img.naturalHeight > 4096 ||
          img.naturalWidth * img.naturalHeight > 4194304) return status(fallback);
      pictures.delete(url);
      pictures.set(url, src);
      if (pictures.size > 16) pictures.delete(pictures.keys().next().value);
      box.removeAttribute("aria-description");
      box.replaceChildren(img);
    };
    img.onerror = () => status(fallback);
    img.src = src;
  };
  if (pictures.has(url)) return show(pictures.get(url));
  if (/^asset:[A-Za-z0-9_-]+\.(png|jpg|jpeg)$/.test(url)) return show(`images/${url.slice(6)}`);
  let entry = pendingImages.get(url);
  if (!entry) {
    entry = { views: new Set() };
    pendingImages.set(url, entry);
    entry.stop = browserModules().http.listen("request", { url, method: "GET", timeout: 15000 }, result => {
      pendingImages.delete(url);
      for (const view of entry.views) view(result.body && `data:image/png;base64,${result.body}`);
      entry.views.clear();
    });
  }
  entry.views.add(show);
  box.release = () => {
    entry.views.delete(show);
    if (!entry.views.size && pendingImages.get(url) === entry) {
      entry.stop();
      pendingImages.delete(url);
    }
  };
}

function render(node, path, screen, cell, prefix) {
  const el = (tag, className) => {
    const made = document.createElement(tag);
    made.className = className;
    if (node.key) made.dataset.key = node.key;
    made.dataset.path = path.join("/");
    return made;
  };
  const children = (parent, cells = false) => {
    node.children.forEach((child, index) => parent.append(render(child, [...path, index], screen, cells, prefix)));
    return parent;
  };
  const tone = node.props.tone ? ` tone-${node.props.tone}` : "";

  switch (node.kind) {
    case "Column": {
      if (node.props.dialog) {
        const overlay = el("div", "t-dialog");
        const panel = document.createElement("section");
        panel.setAttribute("role", "alertdialog");
        panel.setAttribute("aria-label", node.props.text);
        const title = document.createElement("strong");
        title.textContent = node.props.text;
        const detail = document.createElement("p");
        detail.textContent = node.props.detail;
        detail.id = `${prefix}-dialog-detail`;
        panel.setAttribute("aria-describedby", detail.id);
        const actions = document.createElement("div");
        actions.className = "t-row";
        panel.append(title, detail, children(actions));
        overlay.append(panel);
        overlay.addEventListener("keydown", event => {
          if (event.key === "Escape") screen.send([...path, 0], "Tap");
        });
        return overlay;
      }
      const box = children(el("div", "t-column"));
      box.style.gap = `${node.props.spacing ?? 0}px`;
      if (node.props.card) box.classList.add("t-card");
      if (node.props.summary) box.classList.add("t-summary");
      if (node.props.lightAccent !== undefined) {
        box.classList.add("t-theme");
        for (const [token, name] of Object.entries({
          Accent: "accent", OnAccent: "on-accent", Card: "card", Border: "border",
        })) {
          const light = rgb(node.props[`light${token}`]);
          const dark = rgb(node.props[`dark${token}`]);
          box.style.setProperty(`--${name}`, `light-dark(${light}, ${dark})`);
        }
        box.style.setProperty("--radius", `${node.props.radius}px`);
      }
      return box;
    }
    case "Row": {
      const box = children(el("div", "t-row"));
      box.style.gap = `${Math.max(node.props.spacing ?? 0, 2)}px`;
      return box;
    }
    case "List":
      // A list scrolls only when it fills, as a child of the root column. Otherwise the screen does.
      return children(el("div", `t-list${path.length === 1 && node.props.fill ? " fill" : ""}`));
    case "Grid": {
      const ruled = Boolean(node.props.ruled);
      const box = children(el("div", `t-grid${node.props.square ? " square" : ""}${ruled ? " ruled" : ""}`), ruled);
      box.style.setProperty("--gap", `${node.props.spacing ?? 0}px`);
      box.style.setProperty("--cols", Math.max(node.props.columns ?? 1, 1));
      box.style.gridTemplateColumns = `repeat(${Math.max(node.props.columns ?? 1, 1)}, 1fr)`;
      box.style.gap = `${node.props.spacing ?? 0}px`;
      return box;
    }
    case "Text": {
      const text = el("div", `t-text${tone}${node.props.align ? ` align-${node.props.align}` : ""}`);
      text.textContent = node.props.text ?? "";
      if (node.props.badge) text.classList.add("t-badge");
      if (node.props.style) text.dataset.style = node.props.style;
      if (node.props.heading) {
        text.setAttribute("role", "heading");
        text.setAttribute("aria-level", node.props.style === "section" ? "2" : "1");
      }
      if (node.props.label) text.setAttribute("aria-label", node.props.label);
      return text;
    }
    case "Button": {
      const shade = node.props.shade ? ` shade-${node.props.shade}` : "";
      const button = el("button", `${cell ? "t-cell" : "t-button"}${tone}${shade}`);
      button.textContent = node.props.text ?? "";
      if (!cell && node.props.variant) button.dataset.variant = node.props.variant;
      if (node.props.label) button.setAttribute("aria-label", node.props.label);
      if (node.props.selected) button.setAttribute("aria-pressed", "true");
      button.disabled = Boolean(node.props.disabled);
      // The web has no menu of named actions for a screen reader. They are kept on the node
      // so a test can read them.
      if (node.props.actions) button.dataset.actions = node.props.actions;
      button.addEventListener("click", () => screen.send(path, "Tap"));
      return button;
    }
    case "TextField": {
      const input = el("input", "t-field");
      fieldNodes.set(input, node);
      input.value = node.props.value ?? "";
      input.placeholder = node.props.placeholder ?? "";
      input.disabled = Boolean(node.props.disabled);
      if (node.props.label) input.setAttribute("aria-label", node.props.label);
      input.addEventListener("input", () => screen.send(path, "Input", { text: input.value }));
      const feedback = node.props.error || node.props.help;
      if (!node.props.text && !feedback) return input;
      // The label is the field's name: drawn with it, and what a screen reader says for it.
      const box = document.createElement("label");
      box.className = "t-labeled";
      const name = document.createElement("span");
      name.textContent = node.props.text;
      box.append(name, input);
      if (feedback) {
        const note = document.createElement("small");
        note.id = `${prefix}-${path.join("-")}-note`;
        name.id = `${note.id}-label`;
        if (node.props.text) input.setAttribute("aria-labelledby", name.id);
        note.textContent = feedback;
        input.setAttribute("aria-describedby", note.id);
        if (node.props.error) {
          input.setAttribute("aria-invalid", "true");
          note.setAttribute("role", "alert");
        }
        box.append(note);
      }
      return box;
    }
    case "Toggle": {
      const box = el("label", "t-toggle");
      const label = document.createElement("span");
      label.textContent = node.props.text ?? "";
      const input = document.createElement("input");
      input.type = "checkbox";
      input.role = "switch";
      input.checked = Boolean(node.props.on);
      input.disabled = Boolean(node.props.disabled);
      if (node.props.label) input.setAttribute("aria-label", node.props.label);
      input.addEventListener("change", () => screen.send(path, "Switch", { flag: input.checked }));
      const track = document.createElement("span");
      track.className = "t-switch";
      box.append(label, input, track);
      return box;
    }
    case "Progress": {
      const { text, percent } = node.props;
      const box = el("div", "t-progress t-text");
      box.setAttribute("role", "progressbar");
      box.setAttribute("aria-label", text);
      const label = document.createElement("span");
      label.textContent = text;
      box.append(label);
      if (percent === undefined) {
        box.classList.add("busy");
      } else {
        box.setAttribute("aria-valuenow", percent);
        const value = document.createElement("span");
        value.textContent = `${percent}%`;
        const track = document.createElement("div");
        track.style.setProperty("--complete", `${percent}%`);
        box.append(value, track);
      }
      return box;
    }
    case "Image": {
      const image = el("div", "t-image t-text");
      picture(image, node.props);
      return image;
    }
    case "Spacer":
      return el("div", "t-spacer");
    default: {
      const unknown = el("div", "t-unknown");
      unknown.textContent = `? ${node.kind}`;
      return unknown;
    }
  }
}
