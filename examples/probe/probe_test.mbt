///|
/// V-02: the probe does what each message tells it, so a trace can steer it.
test "a tap makes the call and opens the stream its button names" {
  let rt = @tide.Runtime::start(@probe.app, effects=@probe.effects)
  inspect(
    rt.element().outline(),
    content=(
      #|Column spacing=8
      #|  Text #handled "0 handled"
      #|  Text #streams "0 streams"
      #|  List #buttons
      #|    Button #do-quiet-keep "do-quiet-keep" on:tap
      #|    Button #do-quiet-open "do-quiet-open" on:tap
      #|    Button #do-call-keep "do-call-keep" on:tap
      #|    Button #do-call-open "do-call-open" on:tap
      #|
    ),
  )
  assert_eq(rt.take_calls().length(), 0)
  rt.tap("do-call-open")
  assert_eq(rt.read("handled"), "1 handled")
  assert_eq(rt.take_calls().map(fn(call) { call.name }), ["probe.ask"])
  assert_eq(rt.listening(), ["probe.stream"])
  // The screen now offers to close the stream, with and without a call.
  inspect(
    rt.element().outline(),
    content=(
      #|Column spacing=8
      #|  Text #handled "1 handled"
      #|  Text #streams "1 streams"
      #|  List #buttons
      #|    Button #do-quiet-keep "do-quiet-keep" on:tap
      #|    Button #do-quiet-open "do-quiet-open" on:tap
      #|    Button #do-quiet-close-0 "do-quiet-close-0" on:tap
      #|    Button #do-call-keep "do-call-keep" on:tap
      #|    Button #do-call-open "do-call-open" on:tap
      #|    Button #do-call-close-0 "do-call-close-0" on:tap
      #|
    ),
  )
  rt.tap("do-quiet-close-0")
  assert_eq(rt.listening(), [])
  assert_eq(rt.read("streams"), "0 streams")
}

///|
/// V-02: an answer or a stream event carries the next instruction.
test "answers and stream events steer the app, or pass without effect" {
  let rt = @tide.Runtime::start(@probe.app, effects=@probe.effects)
  rt.tap("do-call-open")
  // An answer that does not ask for a change is spent and changes nothing.
  let pass : Json = { "change": false, "call": true, "op": "open" }
  rt.answer("probe.ask", Ok(pass))
  assert_eq(rt.read("handled"), "1 handled")
  assert_eq(rt.take_calls().length(), 1)
  // An event that asks for a call and a second stream gets both.
  let more : Json = { "change": true, "call": true, "op": "open" }
  rt.signal("probe.stream", more)
  assert_eq(rt.read("handled"), "2 handled")
  assert_eq(rt.read("streams"), "2 streams")
  assert_eq(rt.take_calls().map(fn(call) { call.name }), ["probe.ask"])
  // An answer can close a stream by its label.
  let close : Json = {
    "change": true,
    "call": false,
    "op": "close",
    "stream": 0,
  }
  rt.answer("probe.ask", Ok(close))
  assert_eq(rt.read("streams"), "1 streams")
  assert_eq(rt.model().streams, [1])
  assert_true(@probe.instruction("nonsense") is None)
}
