///|
/// Children one under the other. `spacing` is the gap between them.
///
/// ```mbt check
/// test {
///   let screen : @tide.Node[Unit] = @tide.column(
///     [@tide.text("Title"), @tide.text("Body")],
///     spacing=8,
///   )
///   inspect(
///     screen.lower().outline(),
///     content=(
///       #|Column spacing=8
///       #|  Text "Title"
///       #|  Text "Body"
///       #|
///     ),
///   )
/// }
/// ```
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
/// Children side by side. `spacing` is the gap between them.
///
/// ```mbt check
/// test {
///   let screen : @tide.Node[Unit] = @tide.row([
///     @tide.button("No", on_tap=()),
///     @tide.button("Yes", on_tap=()),
///   ])
///   inspect(
///     screen.lower().outline(),
///     content=(
///       #|Row
///       #|  Button "No" on:tap
///       #|  Button "Yes" on:tap
///       #|
///     ),
///   )
/// }
/// ```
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
/// A run of children, one under the other, that may be longer than the
/// phone is tall. Who scrolls is the app's choice, and there are two.
///
/// By default the screen scrolls. The list is as tall as its children and
/// moves with everything above and below it.
///
/// With `fill`, the list is the part that scrolls. The screen stays where
/// it is, the list takes the height the rest of the screen leaves, and what
/// is above and below it stays in view: a title, a field to add a row, a
/// button. This is a list with `flex: 1` in React Native. It holds for a
/// list that is a child of the screen's root column. Anywhere deeper, a
/// renderer has no height to give it, and it is drawn as the default.
///
/// ```mbt check
/// test {
///   let screen : @tide.Node[Unit] = @tide.column([
///     @tide.text("Groceries"),
///     @tide.list([@tide.text("Milk"), @tide.text("Eggs")], fill=true),
///     @tide.button("Clear", on_tap=()),
///   ])
///   inspect(
///     screen.lower().outline(),
///     content=(
///       #|Column
///       #|  Text "Groceries"
///       #|  List fill=true
///       #|    Text "Milk"
///       #|    Text "Eggs"
///       #|  Button "Clear" on:tap
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] list(
  children : Array[Node[Msg]],
  fill~ : Bool = false,
  key? : String,
) -> Node[Msg] {
  let props : Array[(String, Prop)] = if fill {
    [("fill", Flag(true))]
  } else {
    []
  }
  { kind: List, key, props, handlers: [], children, }
}

///|
/// A piece of text. `tone` says what it means and `align` where it sits.
///
/// `heading` marks a title. A screen reader announces it as one and lets
/// its user jump between headings. `spoken` is what it says in place of
/// the text, for text that only makes sense seen, like "3:07" or "2/9".
///
/// ```mbt check
/// test {
///   let screen : @tide.Node[Unit] = @tide.column([
///     @tide.text("Sudoku", heading=true),
///     @tide.text("3:07", tone=Muted, align=End, spoken="3 minutes 7 seconds"),
///   ])
///   inspect(
///     screen.lower().outline(),
///     content=(
///       #|Column
///       #|  Text "Sudoku" heading=true
///       #|  Text "3:07" tone="muted" label="3 minutes 7 seconds" align="end"
///       #|
///     ),
///   )
/// }
/// ```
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
/// Something to tap. A tap sends `on_tap` to `update`.
///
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
///
/// ```mbt check
/// test {
///   let screen : @tide.Node[String] = @tide.column([
///     @tide.button("Easy", on_tap="easy", selected=true, shade=Fill),
///     @tide.button("Delete", on_tap="delete", tone=Danger, disabled=true),
///     @tide.button("Milk", on_tap="open", actions=[("Remove", "remove")]),
///   ])
///   inspect(
///     screen.lower().outline(),
///     content=(
///       #|Column
///       #|  Button "Easy" selected=true shade="fill" on:tap
///       #|  Button "Delete" tone="danger" disabled=true
///       #|  Button "Milk" actions="Remove" on:tap on:act
///       #|
///     ),
///   )
/// }
/// ```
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
/// One line of text to type. Every change sends `on_input` with all of the
/// text. The field shows `value`, so keep what arrives in the model.
///
/// `label` is the field's name. It is drawn with the field and stays there
/// once something is typed, and a screen reader says it, so give every
/// field one. A placeholder is not a name: it goes away when there is a
/// value. `spoken` replaces the label for a screen reader, and names a
/// field that has no label.
///
/// ```mbt check
/// test {
///   let app : @tide.App[String, String] = {
///     init: "",
///     update: fn(_, typed) { typed },
///     view: fn(name) {
///       @tide.text_field(
///         name,
///         on_input=fn(typed) { typed },
///         label="Name",
///         placeholder="Your name",
///         key="name",
///       )
///     },
///   }
///   let rt = @tide.Runtime::start(app)
///   rt.type_text("name", "Ada")
///   inspect(
///     rt.element().outline(),
///     content=(
///       #|TextField #name "Name" value="Ada" placeholder="Your name" on:input
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] text_field(
  value : String,
  on_input~ : (String) -> Msg,
  label~ : String = "",
  placeholder~ : String = "",
  disabled~ : Bool = false,
  spoken? : String,
  key? : String,
) -> Node[Msg] {
  let props = [("value", Str(value)), ("placeholder", Str(placeholder))]
  if label != "" {
    props.push(("text", Str(label)))
  }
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
/// A switch. Flipping it sends `on_switch` with where it now stands. It shows
/// `on`, so keep what arrives in the model.
///
/// A screen reader says the label, then on or off. `spoken` replaces the
/// label for it.
///
/// ```mbt check
/// test {
///   let app : @tide.App[Bool, Bool] = {
///     init: false,
///     update: fn(_, on) { on },
///     view: fn(on) {
///       @tide.toggle("Wi-Fi", on~, on_switch=fn(on) { on }, key="wifi")
///     },
///   }
///   let rt = @tide.Runtime::start(app)
///   rt.switch("wifi", true)
///   inspect(
///     rt.element().outline(),
///     content=(
///       #|Toggle #wifi "Wi-Fi" on=true on:switch
///       #|
///     ),
///   )
/// }
/// ```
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
/// A picture from `url`.
///
/// `label` is required so every image has an accessibility description.
///
/// ```mbt check
/// test {
///   let picture : @tide.Node[Unit] = @tide.image(
///     "https://example.com/wave.png",
///     label="A wave",
///   )
///   inspect(
///     picture.lower().outline(),
///     content=(
///       #|Image url="https://example.com/wave.png" label="A wave"
///       #|
///     ),
///   )
/// }
/// ```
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
///
/// ```mbt check
/// test {
///   let board : @tide.Node[Unit] = @tide.grid(
///     [@tide.text("1"), @tide.text("2"), @tide.text("3"), @tide.text("4")],
///     columns=2,
///     square=true,
///   )
///   inspect(
///     board.lower().outline(),
///     content=(
///       #|Grid columns=2 square=true
///       #|  Text "1"
///       #|  Text "2"
///       #|  Text "3"
///       #|  Text "4"
///       #|
///     ),
///   )
/// }
/// ```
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
/// An empty gap between two children. Both renderers draw it at one small
/// fixed size today. A gap that stretches is spec item C-10.
///
/// ```mbt check
/// test {
///   let bar : @tide.Node[Unit] = @tide.column([
///     @tide.text("Sudoku"),
///     @tide.spacer(),
///     @tide.text("3:07"),
///   ])
///   inspect(
///     bar.lower().outline(),
///     content=(
///       #|Column
///       #|  Text "Sudoku"
///       #|  Spacer
///       #|  Text "3:07"
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] spacer() -> Node[Msg] {
  { kind: Spacer, key: None, props: [], handlers: [], children: [], }
}
