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
pub fn[Msg] call(
  name : String,
  args : Json,
  reply~ : (Result[Json, String]) -> Msg?,
) -> Call[Msg] {
  { name, args, reply: Some(reply), }
}

///|
/// A call with no answer.
pub fn[Msg] tell(name : String, args : Json) -> Call[Msg] {
  { name, args, reply: None, }
}

///|
/// When an app talks to the phone. `update` stays pure: `after` sees the
/// model that `update` produced and the message that produced it, and
/// returns the calls to make.
pub(all) struct Effects[Model, Msg] {
  at_start : Array[Call[Msg]]
  after : (Model, Msg) -> Array[Call[Msg]]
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
