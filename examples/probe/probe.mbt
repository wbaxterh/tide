///|
/// What a message does to the streams the app listens to.
#derive(Eq, Debug)
pub(all) enum Op {
  Keep
  Open
  Close(Int32)
}

///|
/// An app with no purpose of its own. Every message says what the app
/// should do next: whether to make a call, and whether to start or stop a
/// stream. That lets a test, or a trace of the protocol model, steer the
/// runtime through any sequence of calls, answers and streams. See
/// `scripts/replay.mjs`.
#derive(Eq, Debug)
pub(all) struct Model {
  /// How many messages the app has handled.
  handled : Int32
  /// The streams the app is listening to, oldest first, by label.
  streams : Array[Int32]
  /// The label the next stream gets. Labels are never reused.
  next_label : Int32
}

///|
#derive(Debug)
pub(all) enum Msg {
  Do(call~ : Bool, op~ : Op)
}

///|
pub fn update(model : Model, msg : Msg) -> Model {
  let Do(op~, ..) = msg
  let handled = model.handled + 1
  match op {
    Keep => { ..model, handled, }
    Open =>
      {
        handled,
        streams: [..model.streams, model.next_label],
        next_label: model.next_label + 1,
      }
    Close(label) =>
      {
        ..model,
        handled,
        streams: model.streams.filter(fn(stream) { stream != label }),
      }
  }
}

///|
/// The key of the button that sends `Do(call~, op~)`, like `do-call-close-2`.
pub fn key_of(call~ : Bool, op~ : Op) -> String {
  let first = if call { "call" } else { "quiet" }
  let second = match op {
    Keep => "keep"
    Open => "open"
    Close(label) => "close-\{label}"
  }
  "do-\{first}-\{second}"
}

///|
/// One button for every message the app can be sent right now.
pub fn view(model : Model) -> @tide.Node[Msg] {
  let ops = [Keep, Open, ..model.streams.map(fn(label) { Close(label) })]
  let buttons = []
  for call in [false, true] {
    for op in ops {
      let key = key_of(call~, op~)
      buttons.push(@tide.button(key, on_tap=Do(call~, op~), key~))
    }
  }
  @tide.column(spacing=8, [
    @tide.text("\{model.handled} handled", key="handled"),
    @tide.text("\{model.streams.length()} streams", key="streams"),
    @tide.list(buttons, key="buttons"),
  ])
}

///|
pub let app : @tide.App[Model, Msg] = {
  init: { handled: 0, streams: [], next_label: 0, },
  update,
  view,
}

///|
/// Reads a message out of what the host sent with an answer or a stream
/// event: `{"change":true,"call":false,"op":"close","stream":2}`. Without
/// `"change":true` the app lets it pass and nothing happens.
pub fn instruction(json : Json) -> Msg? {
  guard json is Object(fields) && fields.get("change") is Some(True) else {
    return None
  }
  let call = fields.get("call") is Some(True)
  let op = match (fields.get("op"), fields.get("stream")) {
    (Some(String("open")), _) => Open
    (Some(String("close")), Some(Number(label, ..))) => Close(label.to_int())
    _ => Keep
  }
  Some(Do(call~, op~))
}

///|
/// A message that asks for a call makes one, and its answer is the next
/// instruction. Every stream the model lists is listened to, and each
/// event on one is an instruction too.
pub let effects : @tide.Effects[Model, Msg] = {
  at_start: [],
  after: fn(_, msg) {
    let Do(call~, ..) = msg
    if call {
      [
        @tide.call("probe.ask", {}, reply=fn(result) {
          match result {
            Ok(json) => instruction(json)
            Err(_) => None
          }
        }),
      ]
    } else {
      []
    }
  },
  listen: fn(model) {
    model.streams.map(fn(label) {
      @tide.listen(
        "probe.stream",
        { "label": ToJson::to_json(label) },
        on_event=instruction,
      )
    })
  },
}
