///|
/// The first message a renderer receives: the screen, its version, and
/// any calls the app makes at launch.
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
///     rt.first_frame(),
///     content=(
///       #|{"version":0,"tree":{"kind":"Button","key":"count","props":{"text":["Str","Count 0"]},"events":["Tap"],"children":[]}}
///     ),
///   )
/// }
/// ```
pub fn[Model, Msg] Runtime::first_frame(self : Runtime[Model, Msg]) -> String {
  self.message({
    "version": ToJson::to_json(self.version),
    "tree": ToJson::to_json(self.element),
  })
}

///|
/// One message in, one reply out, both JSON. This is the whole surface a
/// native host needs, so it is the only thing that crosses the FFI.
///
/// An event: `{"version":0,"path":[1,0],"event":"Tap"}`, plus `"text"` for
/// `Input`, `"flag"` for `Switch`, or the action's name in `"text"` for `Act`.
/// An answer to a call: `{"result":3,"ok":<json>}` or
/// `{"result":3,"error":"why"}`.
///
/// Reply: `{"version":1,"patches":[...]}`, or `{"version":1,"error":"..."}`
/// when the message was refused. The renderer keeps its screen on an error.
/// An event from a stream: `{"signal":4,"value":<json>}`.
///
/// Any reply may carry `"calls":[{"id":3,"name":"storage.get",
/// "args":{...},"reply":true}]` for the host to run, `"listen":[...]` in
/// the same shape for streams to start, and `"unlisten":[4]` for streams
/// to stop.
///
/// ```mbt check
/// test {
///   let app : @tide.App[Int32, Unit] = {
///     init: 0,
///     update: fn(n, _) { n + 1 },
///     view: fn(n) { @tide.button("Count \{n}", on_tap=(), key="count") },
///   }
///   let rt = @tide.Runtime::start(app)
///   let tap =
///     #|{"version":0,"path":[],"event":"Tap"}
///   inspect(
///     rt.handle(tap),
///     content=(
///       #|{"version":1,"patches":[["SetProp",{"path":[],"name":"text","value":["Str","Count 1"]}]]}
///     ),
///   )
///   // The same tap again was made on a screen that is gone.
///   inspect(
///     rt.handle(tap),
///     content=(
///       #|{"version":1,"error":"stale"}
///     ),
///   )
/// }
/// ```
pub fn[Model, Msg] Runtime::handle(
  self : Runtime[Model, Msg],
  request : String,
) -> String {
  let reply : Map[String, Json] = try {
    let patches = match parse_request(request) {
      Acted(version~, path~, event~, payload~) =>
        self.dispatch(path, event, version~, payload~)
      Answered(id, result) => self.resolve(id, result)
      Signalled(id, value) => self.signalled(id, value)
    }
    {
      "version": ToJson::to_json(self.version),
      "patches": ToJson::to_json(patches),
    }
  } catch {
    error =>
      {
        "version": ToJson::to_json(self.version),
        "error": ToJson::to_json(error_name(error)),
      }
  }
  self.message(reply)
}

///|
fn[Model, Msg] Runtime::message(
  self : Runtime[Model, Msg],
  fields : Map[String, Json],
) -> String {
  let calls = self.take_calls()
  if calls.length() > 0 {
    fields["calls"] = ToJson::to_json(calls)
  }
  let (opened, closed) = self.take_listens()
  if opened.length() > 0 {
    fields["listen"] = ToJson::to_json(opened)
  }
  if closed.length() > 0 {
    fields["unlisten"] = ToJson::to_json(closed)
  }
  Json::object(fields).stringify()
}

///|
fn error_name(error : DispatchError) -> String {
  match error {
    Stale(..) => "stale"
    NoSuchNode(_) => "no such node"
    NotListening(_, _) => "not listening"
    WrongPayload(_, _) => "wrong payload"
    NotFound(_) => "not found"
    BadRequest(what) => "bad request: \{what}"
    NoSuchCall(_) => "no such call"
  }
}

///|
priv enum Incoming {
  Acted(
    version~ : Int32,
    path~ : Array[Int32],
    event~ : Event,
    payload~ : Payload,
  )
  Answered(Int32, Result[Json, String])
  Signalled(Int32, Json)
}

///|
fn parse_request(request : String) -> Incoming raise DispatchError {
  let json = @json.parse(request) catch { _ => raise BadRequest("not JSON") }
  let fields = match json {
    Object(fields) => fields
    _ => raise BadRequest("not an object")
  }
  if fields.get("result") is Some(Number(id, ..)) {
    return match (fields.get("ok"), fields.get("error")) {
      (_, Some(String(why))) => Answered(id.to_int(), Err(why))
      (Some(value), _) => Answered(id.to_int(), Ok(value))
      _ => raise BadRequest("result needs ok or error")
    }
  }
  if fields.get("signal") is Some(Number(id, ..)) {
    return Signalled(id.to_int(), fields.get("value").unwrap_or(Json::null()))
  }
  let version = match fields.get("version") {
    Some(Number(n, ..)) => n.to_int()
    _ => raise BadRequest("version")
  }
  let path = []
  match fields.get("path") {
    Some(Array(items)) =>
      for item in items {
        match item {
          Number(n, ..) => path.push(n.to_int())
          _ => raise BadRequest("path")
        }
      }
    _ => raise BadRequest("path")
  }
  let event = match fields.get("event") {
    Some(String("Tap")) => Tap
    Some(String("Input")) => Input
    Some(String("Switch")) => Switch
    Some(String("Act")) => Act
    _ => raise BadRequest("event")
  }
  let payload = match (fields.get("text"), fields.get("flag")) {
    (Some(String(text)), _) => TextPayload(text)
    (_, Some(True)) => FlagPayload(true)
    (_, Some(False)) => FlagPayload(false)
    _ => NoPayload
  }
  Acted(version~, path~, event~, payload~)
}
