///|
/// Children one under the other. `spacing` is the gap between them.
/// Pass `theme` once to set the colors and corners of a subtree.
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
  theme? : Theme,
  key? : String,
) -> Node[Msg] {
  let props : Array[(String, Prop)] = [("spacing", Num(spacing))]
  if theme is Some(tokens) {
    for pair in [("light", tokens.light), ("dark", tokens.dark)] {
      let (mode, colors) = pair
      for
        color in [
          ("Accent", colors.accent),
          ("OnAccent", colors.on_accent),
          ("Card", colors.card),
          ("Border", colors.border),
        ] {
        props.push((mode + color.0, Num((color.1 & 0xffffff).to_double())))
      }
    }
    props.push(("radius", Num(tokens.radius.clamp(min=0, max=32))))
  }
  { kind: Column, key, props, handlers: [], children, }
}

///|
/// A ready-to-use light and dark style. Override individual tokens by copy.
///
/// ```mbt check
/// test {
///   let compact = { ..@tide.ocean(), gap: 12, }
///   inspect(
///     compact.gap,
///     content=(
///       #|12
///     ),
///   )
/// }
/// ```
pub fn ocean() -> PageStyle {
  {
    theme: {
      light: {
        accent: 0x00675F,
        on_accent: 0xFFFFFF,
        card: 0xFFFFFF,
        border: 0xCBDAD9,
      },
      dark: {
        accent: 0x70E1CF,
        on_accent: 0x052622,
        card: 0x152A30,
        border: 0x375157,
      },
      radius: 16,
    },
    light: { background: 0xF2F6F5, ink: 0x142724, muted: 0x526762, },
    dark: { background: 0x0D1716, ink: 0xF0F7F5, muted: 0xAEC4BE, },
    inset: 16,
    gap: 16,
    type_scale: 1,
  }
}

///|
/// A nonempty, immutable route stack. Store it in the model and render `top`.
#derive(Debug)
pub struct Stack[R] {
  top : R
  depth : Int32
  priv parent : Stack[R]?
}

///|
/// Start at a root route that cannot be popped.
///
/// ```mbt check
/// test {
///   inspect(@tide.Stack::new("home").top, content="home")
/// }
/// ```
pub fn[R] Stack::new(root : R) -> Stack[R] {
  { top: root, depth: 0, parent: None, }
}

///|
/// Return a stack with a new route above the current one.
///
/// ```mbt check
/// test {
///   let home = @tide.Stack::new("home")
///   inspect(home.push("detail").depth, content="1")
///   inspect(home.depth, content="0")
/// }
/// ```
pub fn[R] Stack::push(self : Stack[R], route : R) -> Stack[R] {
  { top: route, depth: self.depth + 1, parent: Some(self), }
}

///|
/// Return the previous stack, or stay at the root.
///
/// ```mbt check
/// test {
///   let detail = @tide.Stack::new("home").push("list").push("detail")
///   inspect(detail.pop().top, content="list")
///   inspect(detail.pop().pop().pop().top, content="home")
/// }
/// ```
pub fn[R] Stack::pop(self : Stack[R]) -> Stack[R] {
  self.parent.unwrap_or(self)
}

///|
/// A root column with a title, optional subtitle and header actions.
/// Pass the stack depth to distinguish nested pages. Android system Back
/// invokes the visible back action. Omit it at the root.
/// The title key defaults to "title". A back action takes (key, label, message).
/// Insets and gaps are limited to 0 through 32 and type scale to 0.9 through 1.5.
///
/// ```mbt check
/// test {
///   let p = @tide.page("Detail", [], back=("back", "Back", 0))
///   inspect(
///     p.lower().children[0].outline(),
///     content=(
///       #|Column spacing=4
///       #|  Button #back "Back" variant="ghost" on:tap
///       #|  Text #title "Detail" style="title" heading=true
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] page(
  title : String,
  content : Array[Node[Msg]],
  style~ : PageStyle = ocean(),
  back? : (String, String, Msg),
  trailing? : (String, String, Msg),
  subtitle? : String,
  depth? : Int32,
  title_key~ : String = "title",
) -> Node[Msg] {
  let heading = text(title, style=Title, key=title_key)
  let parts = []
  if back is Some((key, label, msg)) {
    parts.push(action(label, key~, on_tap=msg, variant=Ghost))
  }
  if trailing is Some((key, label, msg)) {
    parts.push(
      row([heading, action(label, key~, on_tap=msg, variant=Ghost)], spacing=8),
    )
  } else {
    parts.push(heading)
  }
  if subtitle is Some(detail) {
    parts.push(text(detail, tone=Muted, style=Caption))
  }
  let header = if parts.length() == 1 {
    parts[0]
  } else {
    column(parts, spacing=4)
  }
  let n = column(
    [header, ..content],
    spacing=style.gap.clamp(min=0, max=32),
    theme=style.theme,
  )
  if back is Some((key, _, _)) {
    n.props.push(("backKey", Str(key)))
  }
  if depth is Some(d) {
    n.props.push(("depth", Num(d.to_double())))
  }
  for pair in [("light", style.light), ("dark", style.dark)] {
    let (mode, canvas) = pair
    for
      color in [
        ("Background", canvas.background),
        ("Ink", canvas.ink),
        ("Muted", canvas.muted),
      ] {
      n.props.push((mode + color.0, Num((color.1 & 0xffffff).to_double())))
    }
  }
  n.props.push(("inset", Num(style.inset.clamp(min=0, max=32))))
  n.props.push(("typeScale", Num(style.type_scale.clamp(min=0.9, max=1.5))))
  n
}

///|
/// A prominent value on an accent-tinted card with optional supporting content.
///
/// ```mbt check
/// test {
///   let n : @tide.Node[Unit] = @tide.summary_card("Balance", "$50", key="balance")
///   inspect(
///     n.lower().outline(),
///     content=(
///       #|Column spacing=6 card=true summary=true
///       #|  Text "Balance" style="section" heading=true
///       #|  Text #balance "$50" tone="accent" style="metric"
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] summary_card(
  label : String,
  value : String,
  key~ : String,
  label_key? : String,
  footer~ : Array[Node[Msg]] = [],
) -> Node[Msg] {
  let heading = text(label, style=Section)
  let summary = card(
    [
      { ..heading, key: label_key, },
      text(value, key~, style=Metric, tone=Accent),
      ..footer,
    ],
    spacing=6,
  )
  summary.props.push(("summary", Flag(true)))
  summary
}

///|
/// Highlight one value and group supporting numbers in a quieter card.
/// Each metric is (value key, label, formatted value). The header uses
/// "heading" and "back". Pass a trailing (key, label, message) for a drill-down.
///
/// ```mbt check
/// test {
///   let n = @tide.summary_page(
///     "Overview",
///     ("net", "Balance", "-7"),
///     [("in", "Income", "3"), ("out", "Expenses", "10")],
///     back=0,
///   )
///   inspect(
///     n.lower().children[2].outline(),
///     content=(
///       #|Column spacing=12 card=true
///       #|  Row spacing=8
///       #|    Text "Income" tone="muted"
///       #|    Text #in "3" align="end"
///       #|  Row spacing=8
///       #|    Text "Expenses" tone="muted"
///       #|    Text #out "10" align="end"
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] summary_page(
  title : String,
  primary : (String, String, String),
  metrics : Array[(String, String, String)],
  back~ : Msg,
  back_label~ : String = "Back",
  trailing? : (String, String, Msg),
  subtitle? : String,
  depth~ : Int32 = 1,
  style~ : PageStyle = ocean(),
) -> Node[Msg] {
  let (key, label, value) = primary
  let content = [summary_card(label, value, key~)]
  if !metrics.is_empty() {
    content.push(
      card(
        metrics.map(fn(metric) {
          let (id, name, amount) = metric
          row(
            [text(name, tone=Muted), text(amount, key=id, align=End)],
            spacing=8,
          )
        }),
      ),
    )
  }
  page(
    title,
    content,
    title_key="heading",
    back=("back", back_label, back),
    trailing?,
    subtitle?,
    depth~,
    style~,
  )
}

///|
/// Give peer values the same prominence, in the supplied order. Use
/// `summary_page` instead when a single metric is the headline. Each
/// triple holds a unique value key, label and formatted value.
///
/// ```mbt check
/// test {
///   let screen = @tide.metrics_page(
///     "Activity",
///     [("walk", "Walk", "8"), ("run", "Run", "0")],
///     back=0,
///     subtitle="Kilometers",
///     depth=2,
///   ).lower()
///   inspect(
///     screen.children[1].outline(),
///     content=(
///       #|Column spacing=6 card=true summary=true
///       #|  Text "Walk" style="section" heading=true
///       #|  Text #walk "8" tone="accent" style="metric"
///       #|
///     ),
///   )
///   inspect(
///     screen.children[2].outline(),
///     content=(
///       #|Column spacing=6 card=true summary=true
///       #|  Text "Run" style="section" heading=true
///       #|  Text #run "0" tone="accent" style="metric"
///       #|
///     ),
///   )
///   assert_true(screen.find(fn(n) { n.key == Some("back") }) is Some(_))
///   let empty = @tide.metrics_page("Activity", [], back=0, empty="No trips").lower()
///   inspect(
///     empty.children[1].outline(),
///     content=(
///       #|Column spacing=12 card=true
///       #|  Text "No trips" tone="muted"
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] metrics_page(
  title : String,
  metrics : Array[(String, String, String)],
  back~ : Msg,
  back_label~ : String = "Back",
  subtitle? : String,
  depth~ : Int32 = 1,
  style~ : PageStyle = ocean(),
  empty~ : String = "No data yet",
) -> Node[Msg] {
  let content = metrics.map(fn(metric) {
    let (key, label, value) = metric
    summary_card(label, value, key~)
  })
  if content.is_empty() {
    content.push(card([text(empty, tone=Muted)]))
  }
  page(
    title,
    content,
    title_key="heading",
    back=("back", back_label, back),
    subtitle?,
    depth~,
    style~,
  )
}

///|
/// A full-page editor. Cancel is also the page back action. The model owns
/// validation and decides when to supply the optional inline error.
/// Keys are "heading", "cancel", "save" and "error".
///
/// ```mbt check
/// test {
///   let n = @tide.edit_page(
///     "Edit",
///     [@tide.text_field("", key="title", label="Title", on_input=fn(s) { s })],
///     cancel="cancel",
///     save="save",
///     error="Required",
///   )
///   inspect(
///     n.lower().children[1].outline(),
///     content=(
///       #|Column spacing=12 card=true
///       #|  TextField #title "Title" value="" placeholder="" on:input
///       #|  Text #error "Required" tone="danger"
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] edit_page(
  title : String,
  fields : Array[Node[Msg]],
  cancel~ : Msg,
  save~ : Msg,
  error? : String,
  subtitle? : String,
  save_label~ : String = "Save",
  cancel_label~ : String = "Cancel",
  depth~ : Int32 = 1,
  style~ : PageStyle = ocean(),
) -> Node[Msg] {
  let items = [..fields]
  if error is Some(message) && !message.is_empty() {
    items.push(text(message, key="error", tone=Danger))
  }
  page(
    title,
    [card(items), action(save_label, key="save", on_tap=save)],
    title_key="heading",
    back=("cancel", cancel_label, cancel),
    subtitle?,
    depth~,
    style~,
  )
}

///|
/// Parse a positive ASCII integer without trimming or overflowing Int32.
/// Leading zeros count toward the optional digit limit.
///
/// ```mbt check
/// test {
///   assert_eq(@tide.positive_int("007", digits=3), Some(7))
///   for bad in ["", "0", "-1", "1.0", " 1", "１２", "2147483648"] {
///     assert_eq(@tide.positive_int(bad), None)
///   }
///   assert_eq(@tide.positive_int("2147483647"), Some(2147483647))
///   assert_eq(@tide.positive_int("0001", digits=3), None)
/// }
/// ```
pub fn positive_int(value : String, digits~ : Int32 = 10) -> Int32? {
  if value.length() > digits {
    return None
  }
  let mut number = 0
  for i = 0; i < value.length(); i = i + 1 {
    let digit = value[i].to_int() - 48
    if digit < 0 || digit > 9 || number > (2147483647 - digit) / 10 {
      return None
    }
    number = number * 10 + digit
  }
  if number == 0 {
    None
  } else {
    Some(number)
  }
}

///|
/// A keyed item with an end-aligned value and optional actions below it.
/// The key names the label; the value uses the same key plus ":value".
///
/// ```mbt check
/// test {
///   let n : @tide.Node[Unit] = @tide.data_row("Travel", "$40", key="travel")
///   inspect(
///     n.lower().outline(),
///     content=(
///       #|Column spacing=12 card=true
///       #|  Row spacing=8
///       #|    Text #travel "Travel"
///       #|    Text #travel:value "$40" tone="accent" align="end"
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] data_row(
  label : String,
  value : String,
  key~ : String,
  actions~ : Array[Node[Msg]] = [],
) -> Node[Msg] {
  let fields = [
    row(
      [
        text(label, key~),
        text(value, key=key + ":value", align=End, tone=Accent),
      ],
      spacing=8,
    ),
  ]
  if !actions.is_empty() {
    fields.push(row(actions, spacing=8))
  }
  card(fields)
}

///|
/// A centered explanation for an empty collection, optionally with an action.
///
/// ```mbt check
/// test {
///   let n = @tide.empty_state(
///     "No items",
///     "Add your first item.",
///     action=@tide.action("Add", on_tap=1),
///   )
///   inspect(
///     n.lower().outline(),
///     content=(
///       #|Column spacing=12 card=true
///       #|  Text "No items" style="section" heading=true align="center"
///       #|  Text "Add your first item." tone="muted" align="center"
///       #|  Button "Add" tone="accent" on:tap
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] empty_state(
  title : String,
  detail : String,
  action? : Node[Msg],
) -> Node[Msg] {
  let parts = [
    text(title, style=Section, align=Center),
    text(detail, tone=Muted, align=Center),
  ]
  if action is Some(button) {
    parts.push(button)
  }
  card(parts)
}

///|
/// A padded group with a surface and a border. It is still a column in the
/// tree, so its children keep their normal keys, handlers and reading order.
///
/// ```mbt check
/// test {
///   let group : @tide.Node[Unit] = @tide.card([
///     @tide.text("Balance", style=Section),
///     @tide.text("$120", style=Metric, tone=Accent),
///   ])
///   inspect(
///     group.lower().outline(),
///     content=(
///       #|Column spacing=12 card=true
///       #|  Text "Balance" style="section" heading=true
///       #|  Text "$120" tone="accent" style="metric"
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] card(
  children : Array[Node[Msg]],
  spacing~ : Double = 12,
  key? : String,
) -> Node[Msg] {
  let group = column(children, spacing~)
  { ..group, key, props: [..group.props, ("card", Flag(true))], }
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
  style~ : TextStyle = Body,
  align~ : Align = Start,
  heading~ : Bool = false,
  spoken? : String,
  key? : String,
) -> Node[Msg] {
  let props = with_tone([("text", Str(content))], tone)
  if spoken is Some(words) {
    props.push(("label", Str(words)))
  }
  match style {
    Body => ()
    Title => props.push(("style", Str("title")))
    Section => props.push(("style", Str("section")))
    Caption => props.push(("style", Str("caption")))
    Metric => props.push(("style", Str("metric")))
  }
  if heading || style == Title || style == Section {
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
/// A themed button. Reserve Primary for the main action on a screen.
/// Use `spoken` to distinguish repeated actions such as Edit on each row.
///
/// ```mbt check
/// test {
///   inspect(
///     @tide.action("Back", variant=Ghost, on_tap=0).lower().outline(),
///     content=(
///       #|Button "Back" variant="ghost" on:tap
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] action(
  label : String,
  on_tap~ : Msg,
  variant~ : ActionStyle = Primary,
  selected~ : Bool = false,
  disabled~ : Bool = false,
  spoken? : String,
  key? : String,
) -> Node[Msg] {
  let tone : Tone = match variant {
    Primary => Accent
    Destructive => Danger
    _ => Plain
  }
  let b = button(label, on_tap~, tone~, selected~, disabled~, spoken?)
  let props = match variant {
    Outline => [..b.props, ("variant", Str("outline"))]
    Ghost => [..b.props, ("variant", Str("ghost"))]
    _ => b.props
  }
  { ..b, key, props, }
}

///|
/// A short noninteractive status. Include the meaning in the words.
///
/// ```mbt check
/// test {
///   let n : @tide.Node[Unit] = @tide.badge("Saved")
///   inspect(
///     n.lower().outline(),
///     content=(
///       #|Text "Saved" style="caption" badge=true
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] badge(label : String, key? : String) -> Node[Msg] {
  let n = text(label, style=Caption)
  { ..n, key, props: [..n.props, ("badge", Flag(true))], }
}

///|
/// An inline notice, with no dismissal or interruption of input.
///
/// ```mbt check
/// test {
///   let n : @tide.Node[Unit] = @tide.notice("Offline", "Try again", tone=Danger)
///   inspect(
///     n.lower().outline(),
///     content=(
///       #|Column spacing=4 card=true
///       #|  Text "Offline" tone="danger" style="section" heading=true
///       #|  Text "Try again"
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] notice(
  title : String,
  detail : String,
  tone~ : Tone = Accent,
  key? : String,
) -> Node[Msg] {
  let n = card([text(title, style=Section, tone~), text(detail)], spacing=4)
  { ..n, key, }
}

///|
/// A short single-choice row of (unique key, label, message) options.
/// Keep the selected key in the model.
///
/// ```mbt check
/// test {
///   inspect(
///     @tide.selector([("a", "A", 1), ("b", "B", 2)], selected="a")
///     .lower()
///     .outline(),
///     content=(
///       #|Row spacing=8
///       #|  Button #a "A" tone="accent" selected=true on:tap
///       #|  Button #b "B" variant="outline" on:tap
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] selector(
  options : Array[(String, String, Msg)],
  selected~ : String,
) -> Node[Msg] {
  row(
    options.map(fn(option) {
      let (key, label, msg) = option
      let chosen = key == selected
      action(
        label,
        key~,
        on_tap=msg,
        selected=chosen,
        variant=if chosen { Primary } else { Outline },
      )
    }),
    spacing=8,
  )
}

///|
/// Group fields under a heading with a trailing row of actions.
///
/// ```mbt check
/// test {
///   let n = @tide.form_card(
///     "Edit",
///     [@tide.text_field("", on_input=fn(s) { s })],
///     actions=[@tide.action("Save", on_tap="save")],
///   )
///   inspect(
///     n.lower().outline(),
///     content=(
///       #|Column spacing=12 card=true
///       #|  Text "Edit" style="section" heading=true
///       #|  TextField value="" placeholder="" on:input
///       #|  Row spacing=8
///       #|    Button "Save" tone="accent" on:tap
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] form_card(
  title : String,
  fields : Array[Node[Msg]],
  actions~ : Array[Node[Msg]],
) -> Node[Msg] {
  card([text(title, style=Section), ..fields, row(actions, spacing=8)])
}

///|
/// Append one confirmation to the root column while a decision is pending.
/// Both messages must remove it. System dismissal sends the cancel message.
///
/// ```mbt check
/// test {
///   let n = @tide.confirm(
///     "Discard?",
///     "This clears the draft.",
///     cancel=("keep", "Keep", false),
///     confirm=("discard", "Discard", true),
///   )
///   inspect(
///     n.lower().outline(),
///     content=(
///       #|Column "Discard?" dialog=true detail="This clears the draft."
///       #|  Button #keep "Keep" variant="ghost" on:tap
///       #|  Button #discard "Discard" tone="danger" on:tap
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] confirm(
  title : String,
  detail : String,
  cancel~ : (String, String, Msg),
  confirm~ : (String, String, Msg),
) -> Node[Msg] {
  let n = column([
    action(cancel.1, key=cancel.0, on_tap=cancel.2, variant=Ghost),
    action(confirm.1, key=confirm.0, on_tap=confirm.2, variant=Destructive),
  ])
  {
    ..n,
    props: [
      ("dialog", Flag(true)),
      ("text", Str(title)),
      ("detail", Str(detail)),
    ],
  }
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
    Success => "success"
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
/// A single controlled input. Keep this value in the app model. `error` is
/// the current validation result, even before it is shown. `checked` decides
/// when to show it. The validator must be pure.
#derive(Debug)
pub struct Field {
  initial : String
  value : String
  checked : Bool
  error : String?
  priv validate : (String) -> String?
}

///|
/// Start with a value and a validator that returns None for valid input.
///
/// ```mbt check
/// test {
///   let name = @tide.Field::new("", validate=fn(s) {
///     if s.trim().is_empty() {
///       Some("Enter a name")
///     } else {
///       None
///     }
///   })
///   debug_inspect(
///     name.error,
///     content=(
///       #|Some("Enter a name")
///     ),
///   )
///   inspect(
///     name.checked,
///     content=(
///       #|false
///     ),
///   )
/// }
/// ```
pub fn Field::new(initial : String, validate~ : (String) -> String?) -> Field {
  {
    initial,
    value: initial,
    checked: false,
    error: validate(initial),
    validate,
  }
}

///|
/// Require nonblank text without changing the user's draft.
///
/// ```mbt check
/// test {
///   debug_inspect(
///     @tide.Field::required("  ", "Enter a name").error,
///     content=(
///       #|Some("Enter a name")
///     ),
///   )
/// }
/// ```
pub fn Field::required(initial : String, message : String) -> Field {
  Field::new(initial, validate=fn(s) {
    if s.trim().is_empty() {
      Some(message)
    } else {
      None
    }
  })
}

///|
/// Whether the current value differs from the initial value.
///
/// ```mbt check
/// test {
///   inspect(
///     @tide.Field::required("", "Required").edit("A").dirty(),
///     content=(
///       #|true
///     ),
///   )
/// }
/// ```
pub fn Field::dirty(self : Field) -> Bool {
  self.value != self.initial
}

///|
/// Revalidate on each edit. Once checked, the field shows the new result.
/// Compare `value` with `initial` to tell whether anything changed.
///
/// ```mbt check
/// test {
///   let field = @tide.Field::new("Tea", validate=fn(_) { None })
///   inspect(
///     field.edit("Coffee").value,
///     content=(
///       #|Coffee
///     ),
///   )
///   inspect(
///     field.value,
///     content=(
///       #|Tea
///     ),
///   )
/// }
/// ```
pub fn Field::edit(self : Field, value : String) -> Field {
  { ..self, value, error: (self.validate)(value), }
}

///|
/// Reveal the validation result on submit. Save only if `error` is None.
///
/// ```mbt check
/// test {
///   let field = @tide.Field::new("", validate=fn(_) { Some("Required") })
///   inspect(
///     field.check().checked,
///     content=(
///       #|true
///     ),
///   )
/// }
/// ```
pub fn Field::check(self : Field) -> Field {
  { ..self, checked: true, }
}

///|
/// Restore the original value and hide errors until the next check.
///
/// ```mbt check
/// test {
///   let field = @tide.Field::new("Tea", validate=fn(_) { None })
///   let reset = field.edit("Coffee").check().reset()
///   inspect(
///     reset.value,
///     content=(
///       #|Tea
///     ),
///   )
///   inspect(
///     reset.checked,
///     content=(
///       #|false
///     ),
///   )
/// }
/// ```
pub fn Field::reset(self : Field) -> Field {
  Field::new(self.initial, validate=self.validate)
}

///|
/// A labeled native input. Its error replaces the optional help text after
/// a check. Input still goes through the app's `update`, like `text_field`.
///
/// ```mbt check
/// test {
///   let field = @tide.Field::new("", validate=fn(_) { Some("Required") })
///   let node = @tide.form_field(field.check(), label="Name", key="name", on_input=fn(
///     s,
///   ) {
///     s
///   })
///   inspect(
///     node.lower().outline(),
///     content=(
///       #|TextField #name "Name" value="" placeholder="" error="Required" on:input
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] form_field(
  field : Field,
  label~ : String,
  key~ : String,
  on_input~ : (String) -> Msg,
  help~ : String = "",
  placeholder~ : String = "",
  disabled~ : Bool = false,
) -> Node[Msg] {
  let input = text_field(
    field.value,
    label~,
    key~,
    on_input~,
    placeholder~,
    disabled~,
  )
  let feedback = match (field.checked, field.error) {
    (true, Some(message)) => [("error", Str(message))]
    _ if help != "" => [("help", Str(help))]
    _ => []
  }
  { ..input, props: [..input.props, ..feedback], }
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
/// Show a labeled spinner, or a bar when the percentage is known.
/// Percentages are clamped to 0 through 100. Zero is an empty bar.
///
/// ```mbt check
/// test {
///   let stages : @tide.Node[Unit] = @tide.column([
///     @tide.progress("Connecting"),
///     @tide.progress("Downloading", percent=40),
///   ])
///   inspect(
///     stages.lower().outline(),
///     content=(
///       #|Column
///       #|  Progress "Connecting"
///       #|  Progress "Downloading" percent=40
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] progress(
  text : String,
  percent? : Int32,
  key? : String,
) -> Node[Msg] {
  let props : Array[(String, Prop)] = [("text", Str(text))]
  if percent is Some(value) {
    props.push(("percent", Num(value.clamp(min=0, max=100).to_double())))
  }
  { kind: Progress, key, props, handlers: [], children: [], }
}

///|
/// How the picture fills its frame.
#derive(Eq, Debug)
pub(all) enum ImageFit {
  Cover
  Contain
  Stretch
}

///|
/// A picture from HTTPS or `asset:filename.png` in `assets/images`.
///
/// The label describes the image and doubles as the default failure text.
/// The full-width frame defaults to 160 logical units, centered and cropped.
/// Contain keeps the whole picture; Stretch fills without preserving proportions.
/// An empty URL keeps the compact label-only presentation.
///
/// ```mbt check
/// test {
///   let picture : @tide.Node[Unit] = @tide.image(
///     "https://example.com/wave.png",
///     label="A wave",
///     fit=Contain,
///     height=96,
///     placeholder="Loading",
///     fallback="Offline",
///   )
///   inspect(
///     picture.lower().outline(),
///     content=(
///       #|Image url="https://example.com/wave.png" label="A wave" fit="contain" height=96 placeholder="Loading" fallback="Offline"
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Msg] image(
  url : String,
  label~ : String,
  fit~ : ImageFit = Cover,
  height~ : Int32 = 160,
  placeholder~ : String = "Loading…",
  fallback? : String,
  key? : String,
) -> Node[Msg] {
  let props : Array[(String, Prop)] = [("url", Str(url)), ("label", Str(label))]
  if url != "" {
    let mode = match fit {
      Cover => "cover"
      Contain => "contain"
      Stretch => "fill"
    }
    props.push(("fit", Str(mode)))
    props.push(("height", Num(height.clamp(min=1, max=4096).to_double())))
    props.push(("placeholder", Str(placeholder)))
    props.push(("fallback", Str(fallback.unwrap_or(label))))
  }
  { kind: Image, key, props, handlers: [], children: [], }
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
