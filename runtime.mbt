///|
/// A whole app: a starting state, a pure state transition, and a pure
/// function from state to screen. There is no other place for logic.
pub(all) struct App[Model, Msg] {
  init : Model
  update : (Model, Msg) -> Model
  view : (Model) -> Node[Msg]
}

///|
pub struct Runtime[Model, Msg] {
  app : App[Model, Msg]
  mut model : Model
  mut node : Node[Msg]
  mut element : Element
}

///|
#derive(Eq, Debug)
pub(all) suberror DispatchError {
  NoSuchNode(Array[Int32])
  NotListening(Array[Int32], Event)
  WrongPayload(Event, Payload)
  NotFound(String)
}

///|
pub fn[Model, Msg] Runtime::start(app : App[Model, Msg]) -> Runtime[Model, Msg] {
  let node = (app.view)(app.init)
  { app, model: app.init, node, element: node.lower(), }
}

///|
pub fn[Model, Msg] Runtime::model(self : Runtime[Model, Msg]) -> Model {
  self.model
}

///|
/// The current screen as plain data.
pub fn[Model, Msg] Runtime::element(self : Runtime[Model, Msg]) -> Element {
  self.element
}

///|
/// Feeds a message through `update`, re-renders, and returns the patches
/// a renderer needs to catch up.
pub fn[Model, Msg] Runtime::send(
  self : Runtime[Model, Msg],
  msg : Msg,
) -> Array[Patch] {
  self.model = (self.app.update)(self.model, msg)
  let node = (self.app.view)(self.model)
  let element = node.lower()
  let patches = diff(self.element, element)
  self.node = node
  self.element = element
  patches
}

///|
/// The entry point a native renderer calls when the user does something.
pub fn[Model, Msg] Runtime::dispatch(
  self : Runtime[Model, Msg],
  path : Array[Int32],
  event : Event,
  payload~ : Payload = NoPayload,
) -> Array[Patch] raise DispatchError {
  let mut target = self.node
  for i in path {
    if i < 0 || i >= target.children.length() {
      raise NoSuchNode(path)
    }
    target = target.children[i]
  }
  for entry in target.handlers {
    if entry.0 == event {
      let msg = match (entry.1, payload) {
        (Fire(msg), _) => msg
        (WithText(make), TextPayload(value)) => make(value)
        (WithFlag(make), FlagPayload(value)) => make(value)
        _ => raise WrongPayload(event, payload)
      }
      return self.send(msg)
    }
  }
  raise NotListening(path, event)
}
