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
  mut version : Int32
  effects : Effects[Model, Msg]?
  waiting : Map[Int32, (String, (Result[Json, String]) -> Msg?)]
  outbox : Array[Request]
  listeners : Map[Int32, (String, String, (Json) -> Msg?)]
  opened : Array[Request]
  closed : Array[Int32]
  mut next_call : Int32
}

///|
#derive(Eq, Debug)
pub(all) suberror DispatchError {
  NoSuchNode(Array[Int32])
  NotListening(Array[Int32], Event)
  WrongPayload(Event, Payload)
  NotFound(String)
  Stale(sent~ : Int32, current~ : Int32)
  BadRequest(String)
  NoSuchCall(Int32)
}

///|
pub fn[Model, Msg] Runtime::start(
  app : App[Model, Msg],
  effects? : Effects[Model, Msg],
) -> Runtime[Model, Msg] {
  let node = (app.view)(app.init)
  let runtime = {
    app,
    model: app.init,
    node,
    element: node.lower(),
    version: 0,
    effects,
    waiting: Map([]),
    outbox: [],
    listeners: Map([]),
    opened: [],
    closed: [],
    next_call: 0,
  }
  if effects is Some(effects) {
    runtime.queue(effects.at_start)
  }
  runtime.sync_listeners()
  runtime
}

///|
fn[Model, Msg] Runtime::queue(
  self : Runtime[Model, Msg],
  calls : Array[Call[Msg]],
) -> Unit {
  for call in calls {
    let id = self.next_call
    self.next_call = id + 1
    if call.reply is Some(reply) {
      self.waiting.set(id, (call.name, reply))
    }
    self.outbox.push({
      id,
      name: call.name,
      args: call.args,
      wants_reply: call.reply is Some(_),
    })
  }
}

///|
/// Starts the streams the app now wants and stops the ones it no longer
/// does. A stream is the same stream while its name and args are the same.
fn[Model, Msg] Runtime::sync_listeners(self : Runtime[Model, Msg]) -> Unit {
  guard self.effects is Some(effects) else { return }
  let unwanted : Map[String, Int32] = Map([])
  for id, entry in self.listeners {
    unwanted.set(entry.1, id)
  }
  for sub in (effects.listen)(self.model) {
    let key = "\{sub.name} \{sub.args.stringify()}"
    match unwanted.get(key) {
      Some(id) => {
        self.listeners.set(id, (sub.name, key, sub.on_event))
        unwanted.remove(key)
      }
      None => {
        let id = self.next_call
        self.next_call = id + 1
        self.listeners.set(id, (sub.name, key, sub.on_event))
        self.opened.push({
          id,
          name: sub.name,
          args: sub.args,
          wants_reply: false,
        })
      }
    }
  }
  for _, id in unwanted {
    self.listeners.remove(id)
    self.closed.push(id)
  }
}

///|
/// The streams to start and the ids of streams to stop, since last asked.
pub fn[Model, Msg] Runtime::take_listens(
  self : Runtime[Model, Msg],
) -> (Array[Request], Array[Int32]) {
  let result = (self.opened.copy(), self.closed.copy())
  self.opened.clear()
  self.closed.clear()
  result
}

///|
/// Delivers one event from a stream. An event for a stream the app has
/// already stopped is dropped: the host may not have heard yet.
pub fn[Model, Msg] Runtime::signalled(
  self : Runtime[Model, Msg],
  id : Int32,
  value : Json,
) -> Array[Patch] {
  guard self.listeners.get(id) is Some((_, _, on_event)) else { return [] }
  match on_event(value) {
    Some(msg) => self.send(msg)
    None => []
  }
}

///|
/// The calls made since the last time this was asked. The host runs them.
pub fn[Model, Msg] Runtime::take_calls(
  self : Runtime[Model, Msg],
) -> Array[Request] {
  let calls = self.outbox.copy()
  self.outbox.clear()
  calls
}

///|
/// Delivers the host's answer to a call. Each call is answered once.
pub fn[Model, Msg] Runtime::resolve(
  self : Runtime[Model, Msg],
  id : Int32,
  result : Result[Json, String],
) -> Array[Patch] raise DispatchError {
  guard self.waiting.get(id) is Some((_, reply)) else { raise NoSuchCall(id) }
  self.waiting.remove(id)
  match reply(result) {
    Some(msg) => self.send(msg)
    None => []
  }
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
/// How many times the screen has been re-rendered. A renderer learns it
/// with the first screen, adds one per patch batch, and sends it back with
/// every event so the core can tell which screen the user was looking at.
pub fn[Model, Msg] Runtime::version(self : Runtime[Model, Msg]) -> Int32 {
  self.version
}

///|
/// Feeds a message through `update`, re-renders, and returns the patches
/// a renderer needs to catch up.
pub fn[Model, Msg] Runtime::send(
  self : Runtime[Model, Msg],
  msg : Msg,
) -> Array[Patch] {
  self.model = (self.app.update)(self.model, msg)
  if self.effects is Some(effects) {
    self.queue((effects.after)(self.model, msg))
  }
  self.sync_listeners()
  let node = (self.app.view)(self.model)
  let element = node.lower()
  let patches = diff(self.element, element)
  self.node = node
  self.element = element
  self.version = self.version + 1
  patches
}

///|
/// The entry point a native renderer calls when the user does something.
/// `path` only means something on the screen the user saw, so an event
/// sent from an older `version` is refused instead of being misrouted.
pub fn[Model, Msg] Runtime::dispatch(
  self : Runtime[Model, Msg],
  path : Array[Int32],
  event : Event,
  version~ : Int32,
  payload~ : Payload = NoPayload,
) -> Array[Patch] raise DispatchError {
  if version != self.version {
    raise Stale(sent=version, current=self.version)
  }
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
        (Choose(named), TextPayload(name)) => {
          let mut chosen : Msg? = None
          for pair in named {
            if pair.0 == name {
              chosen = Some(pair.1)
              break
            }
          }
          match chosen {
            Some(msg) => msg
            None => raise WrongPayload(event, payload)
          }
        }
        _ => raise WrongPayload(event, payload)
      }
      return self.send(msg)
    }
  }
  raise NotListening(path, event)
}
