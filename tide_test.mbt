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
test "C-12: switching between unknown and bounded progress removes stale percentages" {
  let waiting : @tide.Node[Unit] = @tide.progress("Sync", key="sync")
  let start : @tide.Node[Unit] = @tide.progress("Sync", key="sync", percent=-1)
  let end : @tide.Node[Unit] = @tide.progress("Sync", key="sync", percent=101)
  assert_eq(start.lower().props.get("percent"), Some(Num(0)))
  assert_eq(end.lower().props.get("percent"), Some(Num(100)))
  assert_eq(waiting.lower().props.get("percent"), None)
  check_round_trip(waiting.lower(), start.lower())
  check_round_trip(start.lower(), end.lower())
  check_round_trip(end.lower(), waiting.lower())
}

///|
test "C-22/C-23: editor and summary keep control keys and dispatch page actions" {
  let fields = [
    @tide.text_field("", key="title", label="Title", on_input=fn(s) { s }),
  ]
  let app : @tide.App[String, String] = {
    init: "edit",
    update: fn(_, msg) { msg },
    view: fn(state) {
      if state == "saved" {
        @tide.summary_page(
          "Overview",
          ("total", "Total", "100"),
          [("fees", "Fees", "2")],
          back="edit",
          trailing=("more", "More", "details"),
        )
      } else {
        @tide.edit_page(
          "Edit",
          fields,
          cancel="cancelled",
          save="saved",
          error=if state == "edit" { "Required" } else { "" },
        )
      }
    },
  }
  let rt = @tide.Runtime::start(app)
  let before = rt.element()
  assert_eq(rt.read("error"), "Required")
  rt.tap("cancel")
  assert_eq(rt.model(), "cancelled")
  assert_eq(fields.length(), 1)
  assert_true(rt.element().find(fn(el) { el.key == Some("error") }) is None)
  rt.tap("save")
  check_round_trip(before, rt.element())
  assert_eq(rt.prop_of("total", "style"), "metric")
  assert_eq(rt.prop_of("fees", "style"), "")
  rt.tap("back")
  assert_eq(rt.model(), "edit")
  rt.tap("save")
  rt.tap("more")
  assert_eq(rt.model(), "details")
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
test "I-07: one reorder for a large reverse, no rebuilt rows" {
  let rows : Array[@tide.Node[Unit]] = Array::makei(1000, fn(i) {
    @tide.text("Item \{i}", key="row-\{i}")
  })
  let order = Array::makei(1000, fn(i) { 999 - i })
  let before = @tide.list(rows).lower()
  let after = @tide.list(order.map(fn(i) { rows[i] })).lower()
  assert_eq(@tide.diff(before, after), [Reorder(path=[], order~)])
  check_round_trip(before, after)
}

///|
test "I-07: deletion, insertion and edits on moved descendants use final paths" {
  let a : @tide.Node[Unit] = @tide.text("A", key="a")
  let b = @tide.column([@tide.text("old")], key="b")
  let changed = @tide.column([@tide.text("new")], key="b")
  let c = @tide.text("C", key="c")
  let plain = @tide.text("footer")
  let before = @tide.list([a, b, plain]).lower()
  let after = @tide.list([c, plain, changed]).lower()
  assert_eq(@tide.diff(before, after), [
    Reorder(path=[], order=[2, 1]),
    Insert(path=[], index=0, element=c.lower()),
    SetProp(path=[2, 0], name="text", value=Str("new")),
  ])
  check_round_trip(before, after)
  check_round_trip(after, before)
  let changed_kind = @tide.button("B", key="b", on_tap=())
  assert_eq(@tide.diff(before, @tide.list([changed_kind, a, plain]).lower()), [
    Reorder(path=[], order=[1, 0, 2]),
    Replace(path=[0], element=changed_kind.lower()),
  ])
}

///|
test "I-07: duplicate siblings fall back to position on either side" {
  let a : @tide.Node[Unit] = @tide.text("A", key="a")
  let b = @tide.text("B", key="b")
  let repeated = @tide.row([a, a]).lower()
  let distinct = @tide.row([b, a]).lower()
  assert_eq(@tide.diff(repeated, distinct), [
    Replace(path=[0], element=b.lower()),
  ])
  assert_eq(@tide.diff(distinct, repeated), [
    Replace(path=[0], element=a.lower()),
  ])
  check_round_trip(repeated, distinct)
  check_round_trip(distinct, repeated)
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
  let result = Ok(rt.dispatch([4], Tap, version=rt.version())) catch {
    e => Err(e)
  }
  debug_inspect(
    result,
    content=(
      #|Err(NoSuchNode([4]))
    ),
  )
  rt.tap("Count 0")
  assert_eq(rt.model(), 1)
}

///|
test "an event from an older screen is refused" {
  let app : @tide.App[Int32, Unit] = {
    init: 0,
    update: fn(n, _) { n + 1 },
    view: fn(n) { @tide.button("Count \{n}", on_tap=()) },
  }
  let rt = @tide.Runtime::start(app)
  let seen = rt.version()
  rt.tap("Count 0")
  let late = Ok(rt.dispatch([], Tap, version=seen)) catch { e => Err(e) }
  debug_inspect(
    late,
    content=(
      #|Err(Stale(sent=0, current=1))
    ),
  )
  assert_eq(rt.model(), 1)
}

///|
priv struct Dice {
  mut state : Int64
}

///|
fn Dice::roll(self : Dice, bound : Int32) -> Int32 {
  self.state = (self.state * 1103515245L + 12345L) & 0x7fffffffL
  ((self.state >> 8) % bound.to_int64()).to_int()
}

///|
fn Dice::node(self : Dice, depth : Int32) -> @tide.Node[Unit] {
  let label = "t\{self.roll(3)}"
  let key : String? = if self.roll(4) == 0 {
    Some("k\{self.roll(2)}")
  } else {
    None
  }
  match self.roll(if depth > 2 { 3 } else { 5 }) {
    0 => @tide.text(label, key?)
    1 => @tide.button(label, on_tap=(), key?)
    2 => @tide.toggle(label, on=self.roll(2) == 0, on_switch=fn(_) { () }, key?)
    3 => @tide.column(self.children(depth), key?)
    _ => @tide.row(self.children(depth), spacing=self.roll(2).to_double(), key?)
  }
}

///|
fn Dice::children(self : Dice, depth : Int32) -> Array[@tide.Node[Unit]] {
  Array::makei(self.roll(4), fn(_) { self.node(depth + 1) })
}

///|
test "patches rebuild the next tree for 2000 random pairs" {
  let dice = Dice::{ state: 7L, }
  for _ in 0..<2000 {
    let prev = dice.node(0).lower()
    let next = dice.node(0).lower()
    check_round_trip(prev, next)
    assert_eq(@tide.diff(next, next), [])
  }
}

///|
test "the JSON bridge carries a whole conversation" {
  let app : @tide.App[String, String] = {
    init: "",
    update: fn(_, typed) { typed },
    view: fn(name) {
      @tide.column([
        @tide.text("Hello \{name}"),
        @tide.text_field(name, on_input=fn(typed) { typed }),
      ])
    },
  }
  let rt = @tide.Runtime::start(app)
  inspect(
    rt.first_frame(),
    content=(
      #|{"version":0,"tree":{"kind":"Column","props":{"spacing":["Num",0]},"events":[],"children":[{"kind":"Text","props":{"text":["Str","Hello "]},"events":[],"children":[]},{"kind":"TextField","props":{"value":["Str",""],"placeholder":["Str",""]},"events":["Input"],"children":[]}]}}
    ),
  )
  inspect(
    rt.handle(
      "{\"version\":0,\"path\":[1],\"event\":\"Input\",\"text\":\"Wes\"}",
    ),
    content=(
      #|{"version":1,"patches":[["SetProp",{"path":[0],"name":"text","value":["Str","Hello Wes"]}],["SetProp",{"path":[1],"name":"value","value":["Str","Wes"]}]]}
    ),
  )
  inspect(
    rt.handle(
      "{\"version\":0,\"path\":[1],\"event\":\"Input\",\"text\":\"late\"}",
    ),
    content=(
      #|{"version":1,"error":"stale"}
    ),
  )
  inspect(
    rt.handle("{\"version\":1,\"path\":[0],\"event\":\"Tap\"}"),
    content=(
      #|{"version":1,"error":"not listening"}
    ),
  )
  inspect(
    rt.handle("{\"version\":1,\"path\":[1],\"event\":\"Input\"}"),
    content=(
      #|{"version":1,"error":"wrong payload"}
    ),
  )
  inspect(
    rt.handle("not json"),
    content=(
      #|{"version":1,"error":"bad request: not JSON"}
    ),
  )
  inspect(
    rt.handle("{\"version\":1,\"path\":[1],\"event\":\"Shake\"}"),
    content=(
      #|{"version":1,"error":"bad request: event"}
    ),
  )
  assert_eq(rt.model(), "Wes")
}

///|
test "a list fills only when it is asked to" {
  let rows : Array[@tide.Node[Unit]] = [@tide.text("One")]
  inspect(
    @tide.list(rows, key="plain").lower().outline(),
    content=(
      #|List #plain
      #|  Text "One"
      #|
    ),
  )
  inspect(
    @tide.list(rows, fill=true, key="filling").lower().outline(),
    content=(
      #|List #filling fill=true
      #|  Text "One"
      #|
    ),
  )
}
