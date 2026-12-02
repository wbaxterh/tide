///|
fn screen(labels : Array[String]) -> @tide.Element {
  let node : @tide.Node[Unit] = @tide.column(
    labels.map(fn(label) { @tide.text(label) }),
  )
  node.lower()
}

///|
/// The contract every renderer relies on.
fn check_round_trip(prev : @tide.Element, next : @tide.Element) -> Unit raise {
  assert_eq(@tide.apply(prev, @tide.diff(prev, next)), next)
}

///|
test "identical trees produce no patches" {
  assert_eq(@tide.diff(screen(["a", "b"]), screen(["a", "b"])), [])
}

///|
test "patches rebuild the next tree" {
  check_round_trip(screen(["a", "b", "c"]), screen(["a", "x"]))
  check_round_trip(screen([]), screen(["a", "b"]))
  check_round_trip(screen(["a", "b", "c", "d"]), screen([]))
  let button : @tide.Node[Unit] = @tide.button("Go", on_tap=())
  check_round_trip(screen(["a"]), button.lower())
}

///|
test "shrinking removes from the end first" {
  debug_inspect(
    @tide.diff(screen(["a", "b", "c"]), screen(["a"])),
    content=(
      #|[Remove(path=[], index=2), Remove(path=[], index=1)]
    ),
  )
}

///|
test "dispatch rejects a path that is not on screen" {
  let app : @tide.App[Int32, Unit] = {
    init: 0,
    update: fn(n, _) { n + 1 },
    view: fn(n) { @tide.button("Count \{n}", on_tap=()) },
  }
  let rt = @tide.Runtime::start(app)
  let result = Ok(rt.dispatch([4], Tap)) catch { e => Err(e) }
  debug_inspect(
    result,
    content=(
      #|Err(NoSuchNode([4]))
    ),
  )
  rt.tap("Count 0")
  assert_eq(rt.model(), 1)
}
