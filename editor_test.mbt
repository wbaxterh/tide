///|
priv struct Note {
  name : String
  folder : String
}

///|
fn notebook() -> @tide.Runtime[
  @tide.Editor[Note, Note],
  @tide.EditEvent[Note, Note],
] {
  let app : @tide.App[@tide.Editor[Note, Note], @tide.EditEvent[Note, Note]] = {
    init: @tide.Editor::new(fn(note) { note.name }, waiting=true),
    update: fn(editor, event) {
      editor.update(
        event,
        fill=fn(old) { old.unwrap_or({ name: "", folder: "work", }) },
        parse=fn(d) {
          let name = d.name.trim().to_owned()
          if name.is_empty() {
            Err("Enter a name")
          } else {
            Ok({ ..d, name, })
          }
        },
        conflict="Name taken",
      )
    },
    view: fn(editor) {
      editor.page(
        "Notes",
        fn(event) { event },
        visible=fn(n) { n.folder == "work" },
        describe=fn(n) { n.name },
        fields=fn(d) {
          [
            InputText("name", "Name", d.name, fn(s) { { ..d, name: s, } }),
            Choices("Folder", [("work", "Work"), ("home", "Home")], d.folder, fn(
              s,
            ) {
              { ..d, folder: s, }
            }),
          ]
        },
      )
    },
  }
  @tide.Runtime::start(app)
}

///|
test "C-24: reject, correct and cancel without losing a hidden note" {
  let rt = notebook()
  ignore(rt.send(Create))
  assert_eq(rt.read("status"), "Loading")
  ignore(rt.send(Loaded(Ok(Some([{ name: "Private", folder: "home", }])))))
  rt.tap("new")
  rt.tap("save")
  assert_eq(rt.read("error"), "Enter a name")
  rt.type_text("name", "Private")
  rt.tap("save")
  assert_eq(rt.read("error"), "Name taken")
  assert_false(rt.model().changed)
  rt.type_text("name", " Memo ")
  rt.tap("save")
  assert_true(rt.model().changed)
  assert_eq(rt.read("row:Memo"), "Memo")
  inspect(
    rt.element().children[2].children[1].outline(),
    content=(
      #|Row spacing=8
      #|  Button #edit:Memo "Edit" label="Edit Memo" variant="outline" on:tap
      #|  Button #delete:Memo "Delete" tone="danger" label="Delete Memo" on:tap
      #|
    ),
  )
  rt.tap("edit:Memo")
  assert_false(rt.model().changed)
  rt.type_text("name", "Lost")
  rt.tap("home")
  rt.tap("cancel")
  assert_eq(rt.read("row:Memo"), "Memo")
  rt.tap("edit:Memo")
  rt.tap("home")
  rt.tap("save")
  assert_eq(rt.model().records.get("Memo").unwrap().folder, "home")
  assert_true(rt.element().find(fn(n) { n.key == Some("row:Memo") }) is None)
  assert_eq(rt.model().records.items().length(), 2)
}

///|
test "C-24: only accepted mutations signal persistence" {
  let rt = notebook()
  ignore(rt.send(Loaded(Ok(None))))
  rt.tap("new")
  rt.type_text("name", "A")
  rt.tap("save")
  rt.tap("edit:A")
  ignore(rt.send(Delete("A")))
  assert_false(rt.model().changed)
  rt.type_text("name", "B")
  rt.tap("save")
  assert_true(rt.model().changed)
  assert_true(rt.model().records.get("A") is None)
  rt.tap("delete:B")
  assert_true(rt.model().changed)
  ignore(rt.send(Delete("B")))
  assert_false(rt.model().changed)
  assert_true(rt.model().records.items().is_empty())
}
