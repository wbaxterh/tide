///|
/// Every component in every state it can be in, on one screen. It is not
/// an app anyone ships. Each renderer draws it on a real device, and a
/// check there compares what the device shows and says with this file, so
/// a component is known to work on a platform and not only in Sudoku.
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct Model {
  taps : Int32
  choice : String
  name : String
  wifi : Bool
}

///|
#derive(Debug)
pub(all) enum Msg {
  Counted
  Cleared
  Chose(String)
  Named(String)
  WifiSet(Bool)
}

///|
pub fn update(model : Model, msg : Msg) -> Model {
  match msg {
    Counted => { ..model, taps: model.taps + 1, }
    Cleared => { ..model, taps: 0, }
    Chose(choice) => { ..model, choice, }
    Named(name) => { ..model, name, }
    WifiSet(wifi) => { ..model, wifi, }
  }
}

///|
fn pick(model : Model, name : String) -> @tide.Node[Msg] {
  let chosen = model.choice == name
  @tide.button(
    name,
    on_tap=Chose(name),
    tone=if chosen { Accent } else { Plain },
    selected=chosen,
    key="pick-\{name}",
  )
}

///|
pub fn view(model : Model) -> @tide.Node[Msg] {
  // I-07: move the active field above its greeting on the first keystroke.
  let name = @tide.text_field(
    model.name,
    on_input=fn(value) { Msg::Named(value) },
    label="Name",
    placeholder="Your name",
    key="name",
  )
  let greeting = @tide.text(
    if model.name == "" {
      "Nobody yet"
    } else {
      "Hello, \{model.name}"
    },
    key="hello",
  )
  @tide.column(spacing=12, [
    @tide.text("Gallery", tone=Strong, heading=true, key="title"),
    // Text: each tone, each alignment, and words for a screen reader.
    @tide.text("Plain text", key="text-plain"),
    @tide.text("Muted text", tone=Muted, key="text-muted"),
    @tide.text("Accent text", tone=Accent, key="text-accent"),
    @tide.text("Danger text", tone=Danger, key="text-danger"),
    @tide.text("In the middle", align=Center, key="text-center"),
    @tide.text("At the end", align=End, key="text-end"),
    @tide.text("3/9", spoken="3 of 9", key="text-spoken"),
    // Buttons: a tap, disabled until there is something to clear, a named action.
    @tide.row(spacing=8, [
      @tide.button(
        "Count",
        on_tap=Counted,
        actions=[("Clear the count", Cleared)],
        key="count",
      ),
      @tide.button(
        "Clear",
        on_tap=Cleared,
        tone=Danger,
        disabled=model.taps == 0,
        key="clear",
      ),
    ]),
    @tide.text("Tapped \{model.taps} times", key="taps"),
    // One of several is the selected one.
    @tide.row(spacing=8, [pick(model, "One"), pick(model, "Two")]),
    // The four shades, and words in place of a label that only makes sense seen.
    @tide.row(spacing=8, [
      @tide.button("Flat", on_tap=Counted, key="shade-flat"),
      @tide.button("Tint", on_tap=Counted, shade=Tint, key="shade-tint"),
      @tide.button("Mid", on_tap=Counted, shade=Mid, key="shade-mid"),
      @tide.button("Fill", on_tap=Counted, shade=Fill, key="shade-fill"),
      @tide.button("+1", on_tap=Counted, spoken="Add one", key="plus"),
    ]),
    // A field reports what is typed. A disabled one does not take typing.
    if model.name == "" {
      greeting
    } else {
      name
    },
    if model.name == "" {
      name
    } else {
      greeting
    },
    @tide.text_field(
      "Set by the app",
      on_input=fn(name) { Named(name) },
      label="Status",
      disabled=true,
      spoken="A field that is off",
      key="name-off",
    ),
    // A toggle reports its new value. A disabled one stays where it is.
    @tide.row(spacing=8, [
      @tide.toggle(
        "Wi-Fi",
        on=model.wifi,
        on_switch=fn(on) { WifiSet(on) },
        key="wifi",
      ),
      @tide.toggle(
        "Locked",
        on=true,
        on_switch=fn(on) { WifiSet(on) },
        disabled=true,
        spoken="Locked on",
        key="locked",
      ),
    ]),
    @tide.text(
      if model.wifi {
        "Wi-Fi is on"
      } else {
        "Wi-Fi is off"
      },
      key="wifi-status",
    ),
    @tide.image("", label="A wave", key="wave"),
    @tide.progress("Connecting", key="connecting"),
    @tide.progress("Downloading", percent=40, key="download"),
    @tide.spacer(),
    @tide.grid(
      Array::makei(4, fn(i) {
        @tide.button("Cell \{i + 1}", on_tap=Counted, key="cell-\{i + 1}")
      }),
      columns=2,
      spacing=8,
      key="grid",
    ),
    // A list as it is by default: as tall as its rows, moving with the screen.
    @tide.list(
      Array::makei(3, fn(i) { @tide.text("Row \{i + 1}", key="row-\{i + 1}") }),
      key="rows",
    ),
  ])
}

///|
pub let app : @tide.App[Model, Msg] = {
  init: { taps: 0, choice: "One", name: "", wifi: false, },
  update,
  view,
}
