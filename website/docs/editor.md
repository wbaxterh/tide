---
id: editor
title: Build a collection editor
description: Turn a typed draft into a filtered list and a native form.
---

Suppose a notebook shows work notes but keeps personal notes in the same
store. A rename must check **all** names, including those hidden by the
filter. `Editor` keeps the full collection in the model and filters only
the rows it draws.

## Choose the record and the draft

Use `Editor[Note, Note]` if the inputs already have the shape of a note.
For a numeric field, use a separate draft with a string so an empty or
partially typed number never becomes a stored amount.

```moonbit
struct Note {
  name : String
  folder : String
}

let initial : @tide.Editor[Note, Note] =
  @tide.Editor::new(fn(note) { note.name })
```

## Handle the editor's messages

Use `EditEvent[Note, Note]` as the message type, or wrap it in an app
message. `fill` opens a blank draft or prefills the selected note. `parse`
validates the draft on Save. A rejected save keeps the fields on screen.

```moonbit
fn update(editor : @tide.Editor[Note, Note], event : @tide.EditEvent[Note, Note]) -> @tide.Editor[Note, Note] {
  editor.update(event, fill=fn(old) {
    old.unwrap_or({ name: "", folder: "work" })
  }, parse=fn(d) {
    let name = d.name.trim().to_owned()
    if name.is_empty() { Err("Enter a name") } else { Ok({ ..d, name }) }
  }, conflict="Name taken")
}
```

## Describe the screen

Each setter returns a new draft. The page supplies New, Edit, Delete,
Cancel and Save. `visible` chooses the rows and `describe` provides
their text. Each outlined Edit action and destructive Delete action uses
that description in its spoken label. Pass `style` to customize the page
or `controls` to add filters.

```moonbit
editor.page("Notes", fn(event) { event },
  visible=fn(n) { n.folder == "work" },
  describe=fn(n) { n.name },
  fields=fn(d) {
    [
      InputText("name", "Name", d.name, fn(s) { { ..d, name: s } }),
      Choices("Folder", [("work", "Work"), ("home", "Home")],
        d.folder, fn(s) { { ..d, folder: s } }),
    ]
  })
```

Changing a note to Home hides it from this list. Cancel discards the
draft. Delete is immediate. Use the lower-level `Collection` and
`edit_page` if your app needs a confirmation step.

## Add storage

Start with `waiting=true`, derive JSON conversion on the stored record
and send `Loaded(result)` from `persist`. In the save callback, return
`editor.records.snapshot()` only for an editor message that has just
set `editor.changed`. Other messages must return `None`. This keeps
drafts out of storage and avoids repeating writes on unrelated actions.

See the [tested notebook](https://github.com/wbaxterh/tide/blob/main/editor_test.mbt)
and the [API reference](./api) for the full types and examples.
