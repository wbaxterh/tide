///|
/// A request for the phone to do something the core cannot do itself:
/// read storage, vibrate, fetch a URL. The native host looks `name` up
/// (`"storage.get"` is method `get` of module `storage`) and runs real
/// Kotlin or Swift. This is how an app reaches any platform feature.
pub(all) struct Call[Msg] {
  name : String
  args : Json
  reply : ((Result[Json, String]) -> Msg?)?
}

///|
/// A call whose answer comes back as a message. Return `None` from
/// `reply` to drop an answer the app does not care about.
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
///   debug_inspect(
///     rt.take_calls().map(fn(request) { request.name }),
///     content=(
///       #|["storage.get"]
///     ),
///   )
///   rt.answer("storage.get", Ok("Ada"))
///   inspect(
///     rt.read("name"),
///     content=(
///       #|Ada
///     ),
///   )
/// }
/// ```
pub fn[Msg] call(
  name : String,
  args : Json,
  reply~ : (Result[Json, String]) -> Msg?,
) -> Call[Msg] {
  { name, args, reply: Some(reply), }
}

///|
/// Runtime permissions with matching purpose strings in `tide.json`.
#derive(Eq, Debug)
pub(all) enum Permission {
  Camera
  Microphone
  Location
  Contacts
}

///|
/// `Limited` means approximate location or a subset of contacts. `Unavailable`
/// includes undeclared access and unsupported hosts. `Busy` means a request
/// is already in progress. `Denied` also covers access not yet requested.
#derive(Eq, Debug)
pub(all) enum PermissionStatus {
  Granted
  Limited
  Denied
  Restricted
  Unavailable
  Busy
}

///|
/// Check access without prompting. Pass `request=true` after a user action
/// to ask the OS for access. The answer becomes a message in `update`.
///
/// ```mbt check
/// test {
///   let app : @tide.App[@tide.PermissionStatus, @tide.PermissionStatus] = {
///     init: Denied,
///     update: fn(_, status) { status },
///     view: fn(_) { @tide.text("Photos") },
///   }
///   let effects : @tide.Effects[@tide.PermissionStatus, @tide.PermissionStatus] = {
///     at_start: [@tide.permission(Camera, reply=fn(status) { status })],
///     after: fn(_, _) { [] },
///     listen: fn(_) { [] },
///   }
///   let rt = @tide.Runtime::start(app, effects~)
///   rt.answer("permission.check", Ok("granted"))
///   debug_inspect(
///     rt.model(),
///     content=(
///       #|Granted
///     ),
///   )
/// }
/// ```
pub fn[Msg] permission(
  access : Permission,
  request~ : Bool = false,
  reply~ : (PermissionStatus) -> Msg,
) -> Call[Msg] {
  let name = match access {
    Camera => "camera"
    Microphone => "microphone"
    Location => "location"
    Contacts => "contacts"
  }
  let operation = if request {
    "permission.request"
  } else {
    "permission.check"
  }
  call(operation, { "name": ToJson::to_json(name) }, reply=fn(answer) {
    let status : PermissionStatus = match answer {
      Ok(String("granted")) => Granted
      Ok(String("limited")) => Limited
      Ok(String("denied")) => Denied
      Ok(String("restricted")) => Restricted
      Ok(String("busy")) => Busy
      _ => Unavailable
    }
    Some(reply(status))
  })
}

///|
/// A call with no answer.
///
/// ```mbt check
/// test {
///   let app : @tide.App[Int32, Unit] = {
///     init: 0,
///     update: fn(n, _) { n + 1 },
///     view: fn(n) { @tide.button("Count \{n}", on_tap=(), key="count") },
///   }
///   let effects : @tide.Effects[Int32, Unit] = {
///     at_start: [],
///     after: fn(n, _) {
///       [
///         @tide.tell("storage.set", {
///           "key": "count",
///           "value": ToJson::to_json(n),
///         }),
///       ]
///     },
///     listen: fn(_) { [] },
///   }
///   let rt = @tide.Runtime::start(app, effects~)
///   rt.tap("count")
///   let sent = rt.take_calls()
///   inspect(
///     sent[0].args.stringify(),
///     content=(
///       #|{"key":"count","value":1}
///     ),
///   )
///   inspect(
///     sent[0].wants_reply,
///     content=(
///       #|false
///     ),
///   )
/// }
/// ```
pub fn[Msg] tell(name : String, args : Json) -> Call[Msg] {
  { name, args, reply: None, }
}

///|
/// Read a JSON snapshot at startup and write one only when `save` returns
/// Some. Missing data is Ok(None); malformed data and read errors are Err.
/// Keep edits disabled until `restore` reaches update. Writes are unacknowledged.
///
/// ```mbt check
/// test {
///   let fx : @tide.Effects[String, Result[String?, String]] = @tide.persist(
///     "name",
///     restore=fn(result) { result },
///     save=fn(_, _) { None },
///   )
///   inspect(
///     fx.at_start[0].args.stringify(),
///     content=(
///       #|{"key":"name"}
///     ),
///   )
/// }
/// ```
pub fn[Model, Msg, Value : ToJson + @json.FromJson] persist(
  key : String,
  restore~ : (Result[Value?, String]) -> Msg,
  save~ : (Model, Msg) -> Value?,
) -> Effects[Model, Msg] {
  {
    at_start: [
      call("storage.get", { "key": ToJson::to_json(key) }, reply=fn(answer) {
        let result : Result[Value?, String] = match answer {
          Ok(Null) => Ok(None)
          Ok(String(raw)) =>
            try {
              let value : Value = @json.from_json(@json.parse(raw))
              Ok(Some(value))
            } catch {
              _ => Err("Invalid snapshot")
            }
          Ok(_) => Err("Expected stored text")
          Err(error) => Err(error)
        }
        Some(restore(result))
      }),
    ],
    after: fn(model, msg) {
      match save(model, msg) {
        None => []
        Some(value) =>
          [
            tell("storage.set", {
              "key": ToJson::to_json(key),
              "value": ToJson::to_json(ToJson::to_json(value).stringify()),
            }),
          ]
      }
    },
    listen: fn(_) { [] },
  }
}

///|
/// A stream of events from the phone: a timer, a sensor, the app going to
/// the background. The host keeps sending until the app stops asking.
pub(all) struct Sub[Msg] {
  name : String
  args : Json
  on_event : (Json) -> Msg?
}

///|
/// A stream to hear from, for `Effects.listen` to return. Each event goes through
/// `on_event`. Return `None` from it to let an event pass.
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
///   debug_inspect(
///     rt.listening(),
///     content=(
///       #|["clock.tick"]
///     ),
///   )
///   rt.signal("clock.tick", Json::null())
///   rt.signal("clock.tick", Json::null())
///   inspect(
///     rt.read("clock"),
///     content=(
///       #|2 s
///     ),
///   )
///   debug_inspect(
///     rt.listening(),
///     content=(
///       #|[]
///     ),
///   )
/// }
/// ```
pub fn[Msg] listen(
  name : String,
  args : Json,
  on_event~ : (Json) -> Msg?,
) -> Sub[Msg] {
  { name, args, on_event, }
}

///|
/// When an app talks to the phone. `update` stays pure: `after` sees the
/// model that `update` produced and the message that produced it, and
/// returns the calls to make. `listen` says what the app wants to hear
/// about in its current state: the runtime starts and stops the streams
/// as that list changes, so nothing is left running by mistake.
pub(all) struct Effects[Model, Msg] {
  at_start : Array[Call[Msg]]
  after : (Model, Msg) -> Array[Call[Msg]]
  listen : (Model) -> Array[Sub[Msg]]
}

///|
/// A call on its way to the host.
pub(all) struct Request {
  id : Int32
  name : String
  args : Json
  wants_reply : Bool
}

///|
pub impl ToJson for Request with fn to_json(self) {
  {
    "id": ToJson::to_json(self.id),
    "name": ToJson::to_json(self.name),
    "args": self.args,
    "reply": ToJson::to_json(self.wants_reply),
  }
}
