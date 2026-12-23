///|
test "P-12 only a user request prompts, partial access is not a full grant" {
  let rt = @tide.Runtime::start(app, effects~)
  rt.answer("permission.check", Ok("denied"))
  assert_eq(rt.read("status"), "Not allowed")
  rt.tap("request")
  rt.answer("permission.request", Ok("limited"))
  assert_eq(rt.read("status"), "Limited access")
  rt.tap("check")
  rt.answer("permission.check", Ok("granted"))
  assert_eq(rt.read("status"), "Allowed")
  rt.tap("check")
  rt.answer("permission.check", Err("no module"))
  assert_eq(rt.read("status"), "Unavailable")
  rt.tap("check")
  rt.answer("permission.check", Ok(true))
  assert_eq(rt.read("status"), "Unavailable")
  rt.tap("check")
  rt.answer("permission.check", Ok("restricted"))
  assert_eq(rt.read("status"), "Restricted")
  rt.tap("check")
  rt.answer("permission.check", Ok("busy"))
  assert_eq(rt.read("status"), "Another request is open")
}

///|
test "P-12 all four operations use manifest names and default to silent checks" {
  let cases : Array[(@tide.Permission, String)] = [
    (Camera, "camera"),
    (Microphone, "microphone"),
    (Location, "location"),
    (Contacts, "contacts"),
  ]
  for pair in cases {
    let (kind, name) = pair
    let check = @tide.permission(kind, reply=fn(status) { status })
    let ask = @tide.permission(kind, request=true, reply=fn(status) { status })
    assert_eq(check.name, "permission.check")
    assert_eq(ask.name, "permission.request")
    assert_eq(check.args.stringify(), "{\"name\":\"\{name}\"}")
    assert_eq(ask.args.stringify(), check.args.stringify())
  }
}
