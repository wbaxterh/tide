///|
#derive(ToJson, FromJson)
priv struct Note {
  name : String
  folder : String
}

///|
priv struct Model {
  editor : @tide.Editor[Note, Note]
  all : Bool
}

///|
priv enum Msg {
  ShowAll(Bool)
  EditNote(@tide.EditEvent[Note, Note])
}

///|
let app : @tide.App[Model, Msg] = {
  init: {
    editor: @tide.Editor::new(fn(n) { n.name }, waiting=true),
    all: false,
  },
  update: fn(model, msg) {
    match msg {
      ShowAll(all) => { ..model, all, }
      EditNote(event) => {
        let editor = model.editor.update(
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
        { ..model, editor, }
      }
    }
  },
  view: fn(model) {
    model.editor.page(
      "Notes",
      fn(e) { EditNote(e) },
      controls=[
        @tide.selector(
          [
            ("work-only", "Work only", ShowAll(false)),
            ("all", "All notes", ShowAll(true)),
          ],
          selected=if model.all { "all" } else { "work-only" },
        ),
      ],
      visible=fn(n) { model.all || n.folder == "work" },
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

///|
let runtime : @tide.Runtime[Model, Msg] = @tide.Runtime::start(
  app,
  effects=@tide.persist("notes", restore=fn(r) { EditNote(Loaded(r)) }, save=fn(
    model,
    msg,
  ) {
    match msg {
      EditNote(_) if model.editor.changed => model.editor.records.snapshot()
      _ => None
    }
  }),
)

///|
#export_name("tide_first_frame")
pub fn first_frame() -> Bytes {
  @utf8.encode(runtime.first_frame())
}

///|
#export_name("tide_handle")
pub fn handle(request : Bytes) -> Bytes {
  let text = @utf8.decode(request) catch {
    _ => return @utf8.encode("{\"error\":\"bad request: not UTF-8\"}")
  }
  @utf8.encode(runtime.handle(text))
}
