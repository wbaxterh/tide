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
    this.run(frame);
  }

  send(path, event, extra = {}) {
    this.exchange({ version: this.version, path, event, ...extra });
  }

  exchange(request) {
    const reply = JSON.parse(this.core.handle(JSON.stringify(request)));
    this.log.push({ request, reply });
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

/** Draws `screen` into `container` and keeps it current. Skins are CSS: see tide-preview.css. */
export function mount(screen, container) {
  const draw = () => {
    // The screen scrolls, unless the app gave the scrolling to a list that fills: then it is fixed.
    const root = screen.root;
    container.classList.toggle("fixed", root.kind === "Column" && root.children.some((child) => child.kind === "List" && child.props.fill));
    container.replaceChildren(render(root, [], screen));
  };
  screen.views.push(draw);
  draw();
}

function render(node, path, screen, cell = false) {
  const el = (tag, className) => {
    const made = document.createElement(tag);
    made.className = className;
    if (node.key) made.dataset.key = node.key;
    made.dataset.path = path.join("/");
    return made;
  };
  const children = (parent, cells = false) => {
    node.children.forEach((child, index) => parent.append(render(child, [...path, index], screen, cells)));
    return parent;
  };
  const tone = node.props.tone ? ` tone-${node.props.tone}` : "";

  switch (node.kind) {
    case "Column": {
      const box = children(el("div", "t-column"));
      box.style.gap = `${node.props.spacing ?? 0}px`;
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
      if (node.props.heading) {
        text.setAttribute("role", "heading");
        text.setAttribute("aria-level", "1");
      }
      if (node.props.label) text.setAttribute("aria-label", node.props.label);
      return text;
    }
    case "Button": {
      const shade = node.props.shade ? ` shade-${node.props.shade}` : "";
      const button = el("button", `${cell ? "t-cell" : "t-button"}${tone}${shade}`);
      button.textContent = node.props.text ?? "";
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
      input.value = node.props.value ?? "";
      input.placeholder = node.props.placeholder ?? "";
      input.disabled = Boolean(node.props.disabled);
      if (node.props.label) input.setAttribute("aria-label", node.props.label);
      input.addEventListener("input", () => screen.send(path, "Input", { text: input.value }));
      if (!node.props.text) return input;
      // The label is the field's name: drawn with it, and what a screen reader says for it.
      const box = document.createElement("label");
      box.className = "t-labeled";
      const name = document.createElement("span");
      name.textContent = node.props.text;
      box.append(name, input);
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
    case "Image": {
      // No image loader yet, here or on the phones: every renderer shows the description.
      const image = el("div", "t-image t-text");
      image.setAttribute("role", "img");
      image.setAttribute("aria-label", node.props.label ?? "");
      image.textContent = node.props.label ?? "";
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
