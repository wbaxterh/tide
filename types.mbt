///|
/// The closed set of things a screen can be made of.
/// Adding a kind means adding it to both native renderers.
#derive(Eq, Debug, ToJson)
pub(all) enum Kind {
  Column
  Row
  List
  Grid
  Text
  Button
  TextField
  Toggle
  Image
  Spacer
  Progress
}

///|
/// What a piece of text or a button means, not how it looks. Each
/// renderer maps a tone to its platform's own colors and weights.
#derive(Eq, Debug)
pub(all) enum Tone {
  Plain
  Strong
  Muted
  Accent
  Danger
  Success
}

///|
/// Type roles are independent of color. Title and Section are headings.
#derive(Eq, Debug)
pub(all) enum TextStyle {
  Body
  Title
  Section
  Caption
  Metric
}

///|
/// Emphasis of an ordinary action outside a ruled grid.
#derive(Eq, Debug)
pub(all) enum ActionStyle {
  Primary
  Outline
  Ghost
  Destructive
}

///|
/// Opaque RGB colors (0xRRGGBB). Pair accent with readable button text.
/// Card backgrounds must contrast with the platform's light or dark labels.
#derive(Eq, Debug)
pub(all) struct Colors {
  accent : Int32
  on_accent : Int32
  card : Int32
  border : Int32
}

///|
/// Both appearances travel together. A themed column scopes these tokens
/// to its descendants. Radius is in logical units, clamped to 0 through 32.
#derive(Eq, Debug)
pub(all) struct Theme {
  light : Colors
  dark : Colors
  radius : Double
}

///|
/// Colors for a page and the text on it. Choose ink and muted colors
/// readable against both the canvas and the card surface.
#derive(Eq, Debug)
pub(all) struct Canvas {
  background : Int32
  ink : Int32
  muted : Int32
}

///|
/// Root page tokens. The inset also pads cards. The type scale is a
/// multiplier for titles, section headings and metrics before system scaling.
#derive(Eq, Debug)
pub(all) struct PageStyle {
  theme : Theme
  light : Canvas
  dark : Canvas
  inset : Double
  gap : Double
  type_scale : Double
}

///|
/// How much a button's background stands out, apart from what its tone
/// says. Use it to mark things that relate to the user's selection.
#derive(Eq, Debug)
pub(all) enum Shade {
  Flat
  Tint
  Mid
  Fill
}

///|
/// Where text sits in the width it is given.
#derive(Eq, Debug)
pub(all) enum Align {
  Start
  Center
  End
}

///|
/// One value of a node: its text, a size, or a yes or no. Props are what a
/// renderer draws from.
#derive(Eq, Debug, ToJson)
pub(all) enum Prop {
  Str(String)
  Num(Double)
  Flag(Bool)
}

///|
/// What a node can report back from the device.
#derive(Eq, Debug, ToJson)
pub(all) enum Event {
  Tap
  Input
  Switch
  /// One of a node's named actions, chosen from a screen reader's menu.
  Act
}

///|
/// The data that arrives with an event.
#derive(Eq, Debug, ToJson)
pub(all) enum Payload {
  NoPayload
  TextPayload(String)
  FlagPayload(Bool)
}

///|
/// How an event becomes a message for `update`.
pub(all) enum Handler[Msg] {
  Fire(Msg)
  WithText((String) -> Msg)
  WithFlag((Bool) -> Msg)
  /// A message for each name. Any other name is refused.
  Choose(Array[(String, Msg)])
}

///|
/// A view node as app code writes it. It carries closures, so it never
/// leaves MoonBit. `lower` turns it into an `Element` for the renderer.
pub(all) struct Node[Msg] {
  kind : Kind
  key : String?
  props : Array[(String, Prop)]
  handlers : Array[(Event, Handler[Msg])]
  children : Array[Node[Msg]]
}

///|
/// A view node as plain data. This is what gets diffed, snapshotted in
/// tests, and sent to the SwiftUI and Compose renderers.
#derive(Eq, Debug, ToJson)
pub(all) struct Element {
  kind : Kind
  key : String?
  props : Map[String, Prop]
  events : Array[Event]
  children : Array[Element]
}

///|
/// The node as plain data, with its closures left behind. Each handler becomes the
/// name of the event it answers.
///
/// ```mbt check
/// test {
///   let node : @tide.Node[Unit] = @tide.button("Go", on_tap=(), key="go")
///   let element = node.lower()
///   debug_inspect(
///     element.events,
///     content=(
///       #|[Tap]
///     ),
///   )
///   debug_inspect(
///     element.props.get("text"),
///     content=(
///       #|Some(Str("Go"))
///     ),
///   )
/// }
/// ```
pub fn[Msg] Node::lower(self : Node[Msg]) -> Element {
  let props : Map[String, Prop] = Map([])
  for p in self.props {
    props[p.0] = p.1
  }
  {
    kind: self.kind,
    key: self.key,
    props,
    events: self.handlers.map(fn(h) { h.0 }),
    children: self.children.map(fn(c) { c.lower() }),
  }
}
