///|
pub fn[Msg] column(
  children : Array[Node[Msg]],
  spacing~ : Double = 0,
  key? : String,
) -> Node[Msg] {
  {
    kind: Column,
    key,
    props: [("spacing", Num(spacing))],
    handlers: [],
    children,
  }
}

///|
pub fn[Msg] row(
  children : Array[Node[Msg]],
  spacing~ : Double = 0,
  key? : String,
) -> Node[Msg] {
  {
    kind: Row,
    key,
    props: [("spacing", Num(spacing))],
    handlers: [],
    children,
  }
}

///|
/// A vertically scrolling container.
pub fn[Msg] list(children : Array[Node[Msg]], key? : String) -> Node[Msg] {
  { kind: List, key, props: [], handlers: [], children, }
}

///|
/// `heading` marks a title. A screen reader announces it as one and lets
/// its user jump between headings. `spoken` is what it says in place of
/// the text, for text that only makes sense seen, like "3:07" or "2/9".
pub fn[Msg] text(
  content : String,
  tone~ : Tone = Plain,
  align~ : Align = Start,
  heading~ : Bool = false,
  spoken? : String,
  key? : String,
) -> Node[Msg] {
  let props = with_tone([("text", Str(content))], tone)
  if spoken is Some(words) {
    props.push(("label", Str(words)))
  }
  if heading {
    props.push(("heading", Flag(true)))
  }
  match align {
    Start => ()
    Center => props.push(("align", Str("center")))
    End => props.push(("align", Str("end")))
  }
  { kind: Text, key, props, handlers: [], children: [], }
}

///|
/// `spoken` is what a screen reader says in place of the label. Give it
/// when the label alone would not make sense to someone who cannot see
/// where the button is or how it is colored. `selected` says this button
/// is the chosen one of several. A screen reader announces that itself, so
/// leave the word out of `spoken`. The same goes for `disabled`: the
/// button is drawn dimmed, announced as unavailable, and a tap on it is
/// refused by the core whatever the renderer does.
///
/// `actions` are things to do with this button besides tapping it, each
/// with the name a screen reader offers it under: TalkBack's actions menu,
/// VoiceOver's rotor. They save someone who cannot see the screen a trip
/// to another control and back. A name may not contain a line break.
pub fn[Msg] button(
  label : String,
  on_tap~ : Msg,
  tone~ : Tone = Plain,
  shade~ : Shade = Flat,
  selected~ : Bool = false,
  disabled~ : Bool = false,
  actions~ : Array[(String, Msg)] = [],
  spoken? : String,
  key? : String,
) -> Node[Msg] {
  let props = with_tone([("text", Str(label))], tone)
  if spoken is Some(words) {
    props.push(("label", Str(words)))
  }
  if selected {
    props.push(("selected", Flag(true)))
  }
  match shade {
    Flat => ()
    Tint => props.push(("shade", Str("tint")))
    Mid => props.push(("shade", Str("mid")))
    Fill => props.push(("shade", Str("fill")))
  }
  let handlers = unless(disabled, props, (Tap, Fire(on_tap)))
  if !disabled && !actions.is_empty() {
    props.push(("actions", Str(actions.map(fn(a) { a.0 }).join("\n"))))
    handlers.push((Act, Choose(actions)))
  }
  { kind: Button, key, props, handlers, children: [], }
}

///|
/// The handlers of a control. A disabled one has none, so the core refuses
/// its events, and says so in its props for the renderer to draw.
fn[Msg] unless(
  disabled : Bool,
  props : Array[(String, Prop)],
  handler : (Event, Handler[Msg]),
) -> Array[(Event, Handler[Msg])] {
  if disabled {
    props.push(("disabled", Flag(true)))
    []
  } else {
    [handler]
  }
}

///|
fn with_tone(
  props : Array[(String, Prop)],
  tone : Tone,
) -> Array[(String, Prop)] {
  let name = match tone {
    Plain => return props
    Strong => "strong"
    Muted => "muted"
    Accent => "accent"
    Danger => "danger"
  }
  props.push(("tone", Str(name)))
  props
}

///|
/// `spoken` names the field for a screen reader. Give it whenever the
/// placeholder is not a name, since the placeholder goes away once there
/// is a value.
pub fn[Msg] text_field(
  value : String,
  on_input~ : (String) -> Msg,
  placeholder~ : String = "",
  disabled~ : Bool = false,
  spoken? : String,
  key? : String,
) -> Node[Msg] {
  let props = [("value", Str(value)), ("placeholder", Str(placeholder))]
  if spoken is Some(words) {
    props.push(("label", Str(words)))
  }
  {
    kind: TextField,
    key,
    props,
    handlers: unless(disabled, props, (Input, WithText(on_input))),
    children: [],
  }
}

///|
/// A screen reader says the label, then on or off. `spoken` replaces the
/// label for it.
pub fn[Msg] toggle(
  label : String,
  on~ : Bool,
  on_switch~ : (Bool) -> Msg,
  disabled~ : Bool = false,
  spoken? : String,
  key? : String,
) -> Node[Msg] {
  let props = [("text", Str(label)), ("on", Flag(on))]
  if spoken is Some(words) {
    props.push(("label", Str(words)))
  }
  {
    kind: Toggle,
    key,
    props,
    handlers: unless(disabled, props, (Switch, WithFlag(on_switch))),
    children: [],
  }
}

///|
/// `label` is required so every image has an accessibility description.
pub fn[Msg] image(url : String, label~ : String, key? : String) -> Node[Msg] {
  {
    kind: Image,
    key,
    props: [("url", Str(url)), ("label", Str(label))],
    handlers: [],
    children: [],
  }
}

///|
/// Children laid out left to right, `columns` to a line, in cells of
/// equal width. `square` makes every cell as tall as it is wide. `ruled`
/// draws a line in every gap and around the outside, and its buttons
/// become flat cells: tone colors their text, shade their background.
pub fn[Msg] grid(
  children : Array[Node[Msg]],
  columns~ : Int32,
  spacing~ : Double = 0,
  square~ : Bool = false,
  ruled~ : Bool = false,
  key? : String,
) -> Node[Msg] {
  let props = [("columns", Num(columns.to_double())), ("spacing", Num(spacing))]
  if square {
    props.push(("square", Flag(true)))
  }
  if ruled {
    props.push(("ruled", Flag(true)))
  }
  { kind: Grid, key, props, handlers: [], children, }
}

///|
pub fn[Msg] spacer() -> Node[Msg] {
  { kind: Spacer, key: None, props: [], handlers: [], children: [], }
}
