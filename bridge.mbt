///|
/// The first message a renderer receives: the screen and its version.
pub fn[Model, Msg] Runtime::first_frame(self : Runtime[Model, Msg]) -> String {
  let frame : Json = {
    "version": ToJson::to_json(self.version),
    "tree": ToJson::to_json(self.element),
  }
  frame.stringify()
}

///|
/// One event in, one reply out, both JSON. This is the whole surface a
/// native renderer needs, so it is the only thing that crosses the FFI.
///
/// Request: `{"version":0,"path":[1,0],"event":"Tap"}`, plus `"text"` for
/// `Input` or `"flag"` for `Switch`.
/// Reply: `{"version":1,"patches":[...]}`, or `{"version":1,"error":"..."}`
/// when the event was refused. The renderer keeps its screen on an error.
pub fn[Model, Msg] Runtime::handle(
  self : Runtime[Model, Msg],
  request : String,
) -> String {
  let reply : Json = try {
    let (version, path, event, payload) = parse_request(request)
    let patches = self.dispatch(path, event, version~, payload~)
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
  reply.stringify()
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
  }
}

///|
fn parse_request(
  request : String,
) -> (Int32, Array[Int32], Event, Payload) raise DispatchError {
  let json = @json.parse(request) catch { _ => raise BadRequest("not JSON") }
  let fields = match json {
    Object(fields) => fields
    _ => raise BadRequest("not an object")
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
    _ => raise BadRequest("event")
  }
  let payload = match (fields.get("text"), fields.get("flag")) {
    (Some(String(text)), _) => TextPayload(text)
    (_, Some(True)) => FlagPayload(true)
    (_, Some(False)) => FlagPayload(false)
    _ => NoPayload
  }
  (version, path, event, payload)
}
