///|
test "P-05: cancellation closes the request and a stale response cannot replace a retry" {
  let rt = @tide.Runtime::start(@reports.app, effects=@reports.effects)
  let (started, _) = rt.take_listens()
  assert_eq(started.length(), 1)
  guard started[0].args
    is {
      "url": String("http://127.0.0.1:8765/reports"),
      "method": String("GET"),
      "headers": { "Accept": String("application/json"), .. },
      "timeout": Number(30000, ..),
      "body": Null,
      ..
    } else {
    fail("Expected the configured request")
  }
  let first = started[0].id
  assert_eq(rt.read("loading"), "Loading…")
  rt.tap("cancel")
  let (_, stopped) = rt.take_listens()
  assert_eq(stopped, [first])
  rt.tap("load")
  let (next, _) = rt.take_listens()
  assert_true(next[0].id != first)
  ignore(rt.signalled(first, { "status": 503 }))
  assert_eq(rt.read("loading"), "Loading…")
  ignore(rt.signalled(next[0].id, { "error": "Timeout" }))
  assert_eq(rt.read("error"), "Timeout")
  assert_true(rt.listening().is_empty())
  rt.tap("retry")
  rt.signal("http.request", { "status": 200, "body": "e30=" })
  assert_eq(rt.read("error"), "Invalid JSON response")
  rt.tap("retry")
  rt.signal("http.request", { "status": 200, "body": "W10=" })
  assert_eq(rt.read("empty"), "No reports today")
  rt.tap("refresh")
  rt.signal("http.request", {
    "status": 200,
    "body": "W3siYmVhY2giOiJQaWVyIiwic3dlbGwiOiIzIGZ0In1d",
  })
  assert_eq(rt.read("Pier"), "3 ft")
  assert_true(rt.listening().is_empty())
}
