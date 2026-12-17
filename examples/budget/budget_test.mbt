///|
test "C-21: submit reveals errors, edits revalidate, reset restores the last save" {
  let rt = @tide.Runtime::start(@budget.app, effects=@budget.effects)
  rt.answer("storage.get", Ok(Json::null()))
  rt.type_text("name", "  ")
  rt.type_text("limit", "0")
  assert_eq(rt.prop_of("limit", "error"), "")
  rt.tap("save")
  assert_eq(rt.prop_of("name", "error"), "Enter a category.")
  assert_eq(rt.prop_of("limit", "help"), "")
  assert_eq(rt.read("total"), "$450")
  rt.type_text("limit", "12x")
  assert_eq(rt.prop_of("limit", "error"), "Use digits only.")
  rt.type_text("limit", "120")
  assert_eq(rt.prop_of("limit", "error"), "")
  rt.tap("save")
  assert_eq(rt.read("total"), "$450")
  rt.type_text("name", " Travel ")
  rt.tap("save")
  assert_eq(rt.read("category"), "Travel")
  assert_eq(rt.read("total"), "$120")
  rt.type_text("limit", "")
  rt.tap("save")
  rt.tap("reset")
  rt.tap("keep")
  assert_eq(rt.prop_of("limit", "value"), "")
  assert_eq(rt.prop_of("warning", "card"), "true")
  rt.tap("reset")
  rt.tap("discard")
  assert_eq(rt.prop_of("limit", "value"), "120")
  assert_eq(rt.prop_of("limit", "error"), "")
  assert_eq(rt.prop_of("reset", "disabled"), "true")
}

///|
test "L-02: a palette change preserves the draft and patches rebuild the page" {
  let rt = @tide.Runtime::start(@budget.app, effects=@budget.effects)
  rt.answer("storage.get", Ok(Json::null()))
  rt.type_text("name", "Travel")
  let before = rt.element()
  rt.tap("plum")
  let after = rt.element()
  assert_true(before.props.get("lightAccent") != after.props.get("lightAccent"))
  assert_true(before.props.get("darkCard") != after.props.get("darkCard"))
  for prop in ["darkBackground", "lightInk", "inset", "spacing", "typeScale"] {
    assert_true(before.props.get(prop) != after.props.get(prop))
  }
  assert_eq(rt.prop_of("name", "value"), "Travel")
  assert_eq(rt.prop_of("plum", "selected"), "true")
  assert_eq(rt.prop_of("title", "heading"), "true")
  assert_eq(rt.prop_of("total", "heading"), "")
  assert_eq(@tide.apply(before, @tide.diff(before, after)), after)
}

///|
test "D-23: only accepted edits survive restart, newest ten first" {
  let rt = @tide.Runtime::start(@budget.app, effects=@budget.effects)
  ignore(rt.take_calls())
  rt.answer("storage.get", Ok(Json::null()))
  rt.type_text("limit", "0")
  rt.tap("save")
  rt.tap("history")
  rt.tap("back")
  assert_eq(rt.prop_of("limit", "value"), "0")
  assert_true(rt.take_calls().is_empty())
  for i = 1; i <= 11; i = i + 1 {
    rt.type_text("limit", i.to_string())
    rt.tap("save")
  }
  let writes = rt.take_calls()
  assert_eq(writes.length(), 11)
  assert_eq(writes[10].name, "storage.set")
  guard writes[10].args is { "key": String("budget.v1"), "value": raw, .. } else {
    fail("expected stored snapshot")
  }
  let fresh = @tide.Runtime::start(@budget.app, effects=@budget.effects)
  assert_eq(fresh.take_calls()[0].name, "storage.get")
  fresh.answer("storage.get", Ok(raw))
  assert_eq(fresh.read("total"), "$11")
  fresh.tap("history")
  assert_eq(fresh.read("save-0:value"), "$11")
  assert_eq(fresh.read("save-9:value"), "$2")
  assert_eq(fresh.model().history.length(), 10)
  fresh.tap("detail-1")
  assert_eq(fresh.read("saved-limit"), "$10")
  fresh.tap("back")
  assert_eq(fresh.read("title"), "Recent saves")
  fresh.tap("back")
  assert_eq(fresh.read("total"), "$11")
  assert_true(fresh.take_calls().is_empty())
}

///|
test "D-23: a failed restore never overwrites stored data" {
  for
    result in [
      Err("unavailable"),
      Ok(ToJson::to_json("not json")),
      Ok(ToJson::to_json("[{\"name\":\"Rent\",\"limit\":\"0\"}]")),
    ] {
    let rt = @tide.Runtime::start(@budget.app, effects=@budget.effects)
    ignore(rt.take_calls())
    rt.answer("storage.get", result)
    assert_eq(rt.prop_of("load-error", "card"), "true")
    ignore(rt.send(Save))
    assert_true(rt.take_calls().is_empty())
  }
}
