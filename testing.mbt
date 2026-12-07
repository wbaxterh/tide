///|
/// A text prop of the node with this key, or "" when it is not set.
pub fn[Model, Msg] Runtime::prop_of(
  self : Runtime[Model, Msg],
  key : String,
  name : String,
) -> String raise DispatchError {
  let path = match self.element.find(fn(el) { el.key == Some(key) }) {
    Some(path) => path
    None => raise NotFound(key)
  }
  let mut el = self.element
  for i in path {
    el = el.children[i]
  }
  match el.props.get(name) {
    Some(Str(value)) => value
    Some(Flag(value)) => value.to_string()
    Some(Num(value)) => value.to_string()
    None => ""
  }
}

///|
/// Sends one event on the stream named `name`, as the phone would.
pub fn[Model, Msg] Runtime::signal(
  self : Runtime[Model, Msg],
  name : String,
  value : Json,
) -> Unit raise DispatchError {
  for id, entry in self.listeners {
    if entry.0 == name {
      self.signalled(id, value) |> ignore
      return
    }
  }
  raise NotFound(name)
}

///|
/// The names of the streams the app is listening to right now.
pub fn[Model, Msg] Runtime::listening(
  self : Runtime[Model, Msg],
) -> Array[String] {
  let names = []
  for _, entry in self.listeners {
    names.push(entry.0)
  }
  names.sort()
  names
}

///|
/// Answers the oldest unanswered call named `name`, as the phone would.
pub fn[Model, Msg] Runtime::answer(
  self : Runtime[Model, Msg],
  name : String,
  result : Result[Json, String],
) -> Unit raise DispatchError {
  let mut oldest : Int32? = None
  for id, entry in self.waiting {
    if entry.0 == name && oldest.unwrap_or(id) >= id {
      oldest = Some(id)
    }
  }
  guard oldest is Some(id) else { raise NotFound(name) }
  self.resolve(id, result) |> ignore
}

///|
/// A compact text rendering of a screen, one node per line. Snapshot this
/// in tests instead of launching a simulator.
pub fn Element::outline(self : Element) -> String {
  let out = StringBuilder()
  outline_into(self, 0, out)
  out.to_string()
}

///|
fn outline_into(el : Element, depth : Int32, out : StringBuilder) -> Unit {
  for _ in 0..<depth {
    out.write_string("  ")
  }
  out.write_string(kind_name(el.kind))
  if el.key is Some(key) {
    out.write_string(" #\{key}")
  }
  if el.props.get("text") is Some(Str(label)) {
    out.write_string(" \"\{label}\"")
  }
  for name, value in el.props {
    if name == "text" || (name == "spacing" && value == Num(0)) {
      continue
    }
    let shown = match value {
      Str(s) => "\"\{s}\""
      Num(n) => n.to_string()
      Flag(b) => b.to_string()
    }
    out.write_string(" \{name}=\{shown}")
  }
  for event in el.events {
    out.write_string(" on:\{event_name(event)}")
  }
  out.write_string("\n")
  for child in el.children {
    outline_into(child, depth + 1, out)
  }
}

///|
fn kind_name(kind : Kind) -> String {
  match kind {
    Column => "Column"
    Row => "Row"
    List => "List"
    Grid => "Grid"
    Text => "Text"
    Button => "Button"
    TextField => "TextField"
    Toggle => "Toggle"
    Image => "Image"
    Spacer => "Spacer"
  }
}

///|
fn event_name(event : Event) -> String {
  match event {
    Tap => "tap"
    Input => "input"
    Switch => "switch"
    Act => "act"
  }
}

///|
/// Path to the first node, depth first, that `wanted` accepts.
pub fn Element::find(
  self : Element,
  wanted : (Element) -> Bool,
) -> Array[Int32]? {
  if wanted(self) {
    return Some([])
  }
  for i, child in self.children {
    if child.find(wanted) is Some(rest) {
      return Some([i, ..rest])
    }
  }
  None
}

///|
/// Taps the first node with this key, or failing that, this label.
pub fn[Model, Msg] Runtime::tap(
  self : Runtime[Model, Msg],
  target : String,
) -> Unit raise DispatchError {
  self.dispatch(self.locate(target), Tap, version=self.version) |> ignore
}

///|
pub fn[Model, Msg] Runtime::type_text(
  self : Runtime[Model, Msg],
  target : String,
  value : String,
) -> Unit raise DispatchError {
  self.dispatch(
    self.locate(target),
    Input,
    version=self.version,
    payload=TextPayload(value),
  )
  |> ignore
}

///|
/// Chooses one of a node's named actions, as a screen reader's user would.
pub fn[Model, Msg] Runtime::act(
  self : Runtime[Model, Msg],
  target : String,
  name : String,
) -> Unit raise DispatchError {
  self.dispatch(
    self.locate(target),
    Act,
    version=self.version,
    payload=TextPayload(name),
  )
  |> ignore
}

///|
pub fn[Model, Msg] Runtime::switch(
  self : Runtime[Model, Msg],
  target : String,
  on : Bool,
) -> Unit raise DispatchError {
  self.dispatch(
    self.locate(target),
    Switch,
    version=self.version,
    payload=FlagPayload(on),
  )
  |> ignore
}

///|
fn[Model, Msg] Runtime::locate(
  self : Runtime[Model, Msg],
  target : String,
) -> Array[Int32] raise DispatchError {
  let by_key = self.element.find(fn(el) { el.key == Some(target) })
  if by_key is Some(path) {
    return path
  }
  let by_label = self.element.find(fn(el) {
    el.props.get("text") == Some(Str(target))
  })
  match by_label {
    Some(path) => path
    None => raise NotFound(target)
  }
}

///|
/// The text of the first node with this key, for assertions.
pub fn[Model, Msg] Runtime::read(
  self : Runtime[Model, Msg],
  key : String,
) -> String raise DispatchError {
  let path = match self.element.find(fn(el) { el.key == Some(key) }) {
    Some(path) => path
    None => raise NotFound(key)
  }
  let mut el = self.element
  for i in path {
    el = el.children[i]
  }
  match el.props.get("text") {
    Some(Str(text)) => text
    _ => raise NotFound(key)
  }
}

///|
/// The tone of the first node with this key, `"plain"` when none is set.
pub fn[Model, Msg] Runtime::tone_of(
  self : Runtime[Model, Msg],
  key : String,
) -> String raise DispatchError {
  let path = match self.element.find(fn(el) { el.key == Some(key) }) {
    Some(path) => path
    None => raise NotFound(key)
  }
  let mut el = self.element
  for i in path {
    el = el.children[i]
  }
  match el.props.get("tone") {
    Some(Str(tone)) => tone
    _ => "plain"
  }
}
