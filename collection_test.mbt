///|
test "D-24: filtered edits keep hidden records, stable order and old snapshots" {
  let input = [("one", 1), ("two", 2), ("three", 3)]
  let c = @tide.Collection::new(
    fn(row : (String, Int32)) { row.0 },
    waiting=true,
    valid=fn(row) { row.1 > 0 },
  ).restore(Ok(Some(input)))
  input[0] = ("outside", 9)
  assert_eq(c.get("one"), Some(("one", 1)))
  let visible = c.filter(fn(row) { row.1 == 2 })
  assert_eq(visible, [("two", 2)])
  assert_true(c.save(("one", 5), Some("two")) is None)
  assert_true(c.save(("two", 0), Some("two")) is None)
  let renamed = c.save(("new", 4), Some("two")).unwrap()
  assert_true(renamed.save(("four", 4), Some("two")) is None)
  assert_eq(renamed.items(), [("one", 1), ("new", 4), ("three", 3)])
  let changed = renamed.remove("one").save(("three", 6), Some("three")).unwrap()
  let copy = changed.snapshot().unwrap()
  copy[0] = ("changed", 7)
  assert_eq(changed.items(), [("new", 4), ("three", 6)])
  assert_eq(c.items(), [("one", 1), ("two", 2), ("three", 3)])
}

///|
priv enum RecordMsg {
  Restore(Result[Array[String]?, String])
  Add(String)
  Remove(String)
}

///|
fn records() -> @tide.Runtime[@tide.Collection[String], RecordMsg] {
  let app : @tide.App[@tide.Collection[String], RecordMsg] = {
    init: @tide.Collection::new(fn(s) { s }, waiting=true, valid=fn(s) {
      s != "invalid"
    }),
    update: fn(c, msg) {
      match msg {
        Restore(r) => c.restore(r)
        Add(s) => c.save(s, None).unwrap_or(c)
        Remove(s) => c.remove(s)
      }
    },
    view: fn(c) { @tide.text(c.items().join(","), key="items") },
  }
  @tide.Runtime::start(
    app,
    effects=@tide.persist("records", restore=fn(r) { Restore(r) }, save=fn(
      c,
      msg,
    ) {
      match msg {
        Restore(_) => None
        _ => c.snapshot()
      }
    }),
  )
}

///|
test "D-24: a failed read or bad snapshot cannot cause a storage write" {
  let responses : Array[Result[Json, String]] = [
    Err("unavailable"),
    Ok("not JSON"),
    Ok("[42]"),
    Ok("[\" \"]"),
    Ok("[\"x\",\"x\"]"),
    Ok("[\"x\",\"invalid\"]"),
  ]
  for response in responses {
    let rt = records()
    ignore(rt.take_calls())
    ignore(rt.send(Add("too early")))
    rt.answer("storage.get", response)
    assert_true(rt.model().error is Some(_))
    ignore(rt.send(Add("replacement")))
    ignore(rt.send(Remove("x")))
    assert_false(rt.model().ready)
    assert_eq(rt.read("items"), "")
    assert_true(rt.take_calls().is_empty())
  }
}

///|
test "D-24: persist an ordered array and rebuild its lookup index on restart" {
  let rt = records()
  ignore(rt.take_calls())
  rt.answer("storage.get", Ok(Json::null()))
  ignore(rt.send(Add("first")))
  ignore(rt.send(Add("second")))
  ignore(rt.send(Remove("first")))
  ignore(rt.send(Add("third")))
  let writes = rt.take_calls()
  assert_eq(writes.length(), 4)
  guard writes[3].args is { "key": String("records"), "value": raw, .. } else {
    fail("missing stored records")
  }
  assert_eq(raw, Json::string("[\"second\",\"third\"]"))
  let fresh = records()
  ignore(fresh.take_calls())
  fresh.answer("storage.get", Ok(raw))
  assert_eq(fresh.read("items"), "second,third")
  assert_eq(fresh.model().get("third"), Some("third"))
  ignore(fresh.send(Restore(Ok(None))))
  assert_eq(fresh.read("items"), "second,third")
  assert_true(fresh.take_calls().is_empty())
}
