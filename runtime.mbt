///|
/// A whole app: a starting state, a pure state transition, and a pure
/// function from state to screen. There is no other place for logic.
pub(all) struct App[Model, Msg] {
  init : Model
  update : (Model, Msg) -> Model
  view : (Model) -> Node[Msg]
}

///|
/// A running app: its state, the screen that state draws, and the calls and
/// streams it has open. Tests and native hosts both hold one, made by
/// `Runtime::start`. Its fields can be read but not written.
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
/// Why the core refused something. `Stale` is an event from a screen that has
/// since changed. `NoSuchNode`, `NotListening` and `WrongPayload` are events
/// the screen has no place for. `NotFound` is a key or label a test asked for
/// that is not on screen. `BadRequest` is a message that is not the bridge's
/// JSON. `NoSuchCall` is an answer to a call that is not waiting for one.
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
/// Starts an app: draws its first screen, queues the calls in `at_start` and opens
/// the streams it listens to. Leave `effects` out for an app that never talks to
/// the phone.
///
/// ```mbt check
/// test {
///   let app : @tide.App[Int32, Unit] = {
///     init: 0,
///     update: fn(n, _) { n + 1 },
///     view: fn(n) { @tide.button("Count \{n}", on_tap=(), key="count") },
///   }
///   let rt = @tide.Runtime::start(app)
///   inspect(
///     rt.model(),
///     content=(
///       #|0
///     ),
///   )
///   inspect(
///     rt.element().outline(),
///     content=(
///       #|Button #count "Count 0" on:tap
///       #|
///     ),
///   )
/// }
/// ```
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
///
/// ```mbt check
/// test {
///   let app : @tide.App[Int32, Unit] = {
///     init: 0,
///     update: fn(n, _) { n + 1 },
///     view: fn(n) { @tide.text("\{n} s", key="clock") },
///   }
///   let effects : @tide.Effects[Int32, Unit] = {
///     at_start: [],
///     after: fn(_, _) { [] },
///     listen: fn(n) {
///       if n < 2 {
///         [
///           @tide.listen("clock.tick", { "every_ms": 1000 }, on_event=fn(_) {
///             Some(())
///           }),
///         ]
///       } else {
///         []
///       }
///     },
///   }
///   let rt = @tide.Runtime::start(app, effects~)
///   let (opened, closed) = rt.take_listens()
///   inspect(
///     opened[0].name,
///     content=(
///       #|clock.tick
///     ),
///   )
///   inspect(
///     closed.length(),
///     content=(
///       #|0
///     ),
///   )
///   let id = opened[0].id
///   rt.signalled(id, Json::null()) |> ignore
///   rt.signalled(id, Json::null()) |> ignore
///   let (opened, closed) = rt.take_listens()
///   inspect(
///     opened.length(),
///     content=(
///       #|0
///     ),
///   )
///   assert_eq(closed, [id])
/// }
/// ```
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
///
/// ```mbt check
/// test {
///   let app : @tide.App[Int32, Unit] = {
///     init: 0,
///     update: fn(n, _) { n + 1 },
///     view: fn(n) { @tide.text("\{n} s", key="clock") },
///   }
///   let effects : @tide.Effects[Int32, Unit] = {
///     at_start: [],
///     after: fn(_, _) { [] },
///     listen: fn(n) {
///       if n < 2 {
///         [
///           @tide.listen("clock.tick", { "every_ms": 1000 }, on_event=fn(_) {
///             Some(())
///           }),
///         ]
///       } else {
///         []
///       }
///     },
///   }
///   let rt = @tide.Runtime::start(app, effects~)
///   let id = rt.take_listens().0[0].id
///   inspect(
///     rt.signalled(id, Json::null()).length(),
///     content=(
///       #|1
///     ),
///   )
///   inspect(
///     rt.read("clock"),
///     content=(
///       #|1 s
///     ),
///   )
///   rt.signalled(id, Json::null()) |> ignore
///   // The app stopped listening at 2 s. A late tick changes nothing.
///   inspect(
///     rt.signalled(id, Json::null()).length(),
///     content=(
///       #|0
///     ),
///   )
///   inspect(
///     rt.read("clock"),
///     content=(
///       #|2 s
///     ),
///   )
/// }
/// ```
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
///
/// ```mbt check
/// test {
///   let app : @tide.App[String, String] = {
///     init: "...",
///     update: fn(_, name) { name },
///     view: fn(name) { @tide.text(name, key="name") },
///   }
///   let effects : @tide.Effects[String, String] = {
///     at_start: [
///       @tide.call("storage.get", { "key": "name" }, reply=fn(answer) {
///         match answer {
///           Ok(String(name)) => Some(name)
///           _ => None
///         }
///       }),
///     ],
///     after: fn(_, _) { [] },
///     listen: fn(_) { [] },
///   }
///   let rt = @tide.Runtime::start(app, effects~)
///   let calls = rt.take_calls()
///   inspect(
///     ToJson::to_json(calls[0]).stringify(),
///     content=(
///       #|{"id":0,"name":"storage.get","args":{"key":"name"},"reply":true}
///     ),
///   )
///   inspect(
///     rt.take_calls().length(),
///     content=(
///       #|0
///     ),
///   )
/// }
/// ```
pub fn[Model, Msg] Runtime::take_calls(
  self : Runtime[Model, Msg],
) -> Array[Request] {
  let calls = self.outbox.copy()
  self.outbox.clear()
  calls
}

///|
/// Delivers the host's answer to a call. Each call is answered once.
///
/// ```mbt check
/// test {
///   let app : @tide.App[String, String] = {
///     init: "...",
///     update: fn(_, name) { name },
///     view: fn(name) { @tide.text(name, key="name") },
///   }
///   let effects : @tide.Effects[String, String] = {
///     at_start: [
///       @tide.call("storage.get", { "key": "name" }, reply=fn(answer) {
///         match answer {
///           Ok(String(name)) => Some(name)
///           _ => None
///         }
///       }),
///     ],
///     after: fn(_, _) { [] },
///     listen: fn(_) { [] },
///   }
///   let rt = @tide.Runtime::start(app, effects~)
///   let id = rt.take_calls()[0].id
///   rt.resolve(id, Ok("Ada")) |> ignore
///   inspect(
///     rt.read("name"),
///     content=(
///       #|Ada
///     ),
///   )
///   let again = Ok(rt.resolve(id, Ok("Bob"))) catch { e => Err(e) }
///   debug_inspect(
///     again,
///     content=(
///       #|Err(NoSuchCall(0))
///     ),
///   )
/// }
/// ```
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
/// The app's current state.
///
/// ```mbt check
/// test {
///   let app : @tide.App[Int32, Unit] = {
///     init: 0,
///     update: fn(n, _) { n + 1 },
///     view: fn(n) { @tide.button("Count \{n}", on_tap=(), key="count") },
///   }
///   let rt = @tide.Runtime::start(app)
///   rt.tap("count")
///   inspect(
///     rt.model(),
///     content=(
///       #|1
///     ),
///   )
/// }
/// ```
pub fn[Model, Msg] Runtime::model(self : Runtime[Model, Msg]) -> Model {
  self.model
}

///|
/// The current screen as plain data.
///
/// ```mbt check
/// test {
///   let app : @tide.App[Int32, Unit] = {
///     init: 0,
///     update: fn(n, _) { n + 1 },
///     view: fn(n) { @tide.button("Count \{n}", on_tap=(), key="count") },
///   }
///   let rt = @tide.Runtime::start(app)
///   inspect(
///     rt.element().outline(),
///     content=(
///       #|Button #count "Count 0" on:tap
///       #|
///     ),
///   )
/// }
/// ```
pub fn[Model, Msg] Runtime::element(self : Runtime[Model, Msg]) -> Element {
  self.element
}

///|
/// How many times the screen has been re-rendered. A renderer learns it
/// with the first screen, adds one per patch batch, and sends it back with
/// every event so the core can tell which screen the user was looking at.
///
/// ```mbt check
/// test {
///   let app : @tide.App[Int32, Unit] = {
///     init: 0,
///     update: fn(n, _) { n + 1 },
///     view: fn(n) { @tide.button("Count \{n}", on_tap=(), key="count") },
///   }
///   let rt = @tide.Runtime::start(app)
///   inspect(
///     rt.version(),
///     content=(
///       #|0
///     ),
///   )
///   rt.tap("count")
///   inspect(
///     rt.version(),
///     content=(
///       #|1
///     ),
///   )
/// }
/// ```
pub fn[Model, Msg] Runtime::version(self : Runtime[Model, Msg]) -> Int32 {
  self.version
}

///|
/// Feeds a message through `update`, re-renders, and returns the patches
/// a renderer needs to catch up.
///
/// ```mbt check
/// test {
///   let app : @tide.App[Int32, Unit] = {
///     init: 0,
///     update: fn(n, _) { n + 1 },
///     view: fn(n) { @tide.button("Count \{n}", on_tap=(), key="count") },
///   }
///   let rt = @tide.Runtime::start(app)
///   debug_inspect(
///     rt.send(()),
///     content=(
///       #|[SetProp(path=[], name="text", value=Str("Count 1"))]
///     ),
///   )
/// }
/// ```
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
///
/// ```mbt check
/// test {
///   let app : @tide.App[Int32, Unit] = {
///     init: 0,
///     update: fn(n, _) { n + 1 },
///     view: fn(n) { @tide.button("Count \{n}", on_tap=(), key="count") },
///   }
///   let rt = @tide.Runtime::start(app)
///   // The button is the root, so its path is empty.
///   let seen = rt.version()
///   debug_inspect(
///     rt.dispatch([], Tap, version=seen),
///     content=(
///       #|[SetProp(path=[], name="text", value=Str("Count 1"))]
///     ),
///   )
///   let late = Ok(rt.dispatch([], Tap, version=seen)) catch { e => Err(e) }
///   debug_inspect(
///     late,
///     content=(
///       #|Err(Stale(sent=0, current=1))
///     ),
///   )
/// }
/// ```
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
