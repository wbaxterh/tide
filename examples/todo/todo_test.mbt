///|
test "empty screen" {
  let rt = @tide.Runtime::start(@todo.app)
  inspect(
    rt.element().outline(),
    content=(
      #|Column spacing=12
      #|  Text #count "0 left"
      #|  Row spacing=8
      #|    TextField #draft "New item" value="" placeholder="What needs doing?" on:input
      #|    Button #add "Add" on:tap
      #|  List #items fill=true
      #|  Button #clear "Clear done" on:tap
      #|
    ),
  )
}

///|
test "add two items, finish one, clear it" {
  let rt = @tide.Runtime::start(@todo.app)
  rt.type_text("draft", "Wax the board")
  rt.tap("Add")
  rt.type_text("draft", "Book the lift pass")
  rt.tap("Add")
  rt.switch("Wax the board", true)
  inspect(
    rt.element().outline(),
    content=(
      #|Column spacing=12
      #|  Text #count "1 left"
      #|  Row spacing=8
      #|    TextField #draft "New item" value="" placeholder="What needs doing?" on:input
      #|    Button #add "Add" on:tap
      #|  List #items fill=true
      #|    Toggle "Wax the board" on=true on:switch
      #|    Toggle "Book the lift pass" on=false on:switch
      #|  Button #clear "Clear done" on:tap
      #|
    ),
  )
  rt.tap("Clear done")
  inspect(
    rt.element().outline(),
    content=(
      #|Column spacing=12
      #|  Text #count "1 left"
      #|  Row spacing=8
      #|    TextField #draft "New item" value="" placeholder="What needs doing?" on:input
      #|    Button #add "Add" on:tap
      #|  List #items fill=true
      #|    Toggle "Book the lift pass" on=false on:switch
      #|  Button #clear "Clear done" on:tap
      #|
    ),
  )
}

///|
test "adding with an empty draft does nothing" {
  let rt = @tide.Runtime::start(@todo.app)
  rt.tap("Add")
  assert_eq(rt.model().items.length(), 0)
}

///|
test "typing sends one patch, not a new screen" {
  let rt = @tide.Runtime::start(@todo.app)
  let path = rt.element().find(fn(el) { el.key == Some("draft") }).unwrap()
  let patches = rt.dispatch(
    path,
    Input,
    version=rt.version(),
    payload=TextPayload("a"),
  )
  debug_inspect(
    patches,
    content=(
      #|[SetProp(path=[1, 0], name="value", value=Str("a"))]
    ),
  )
}
