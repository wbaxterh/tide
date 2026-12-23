///|
#derive(Eq, Debug)
pub(all) struct Item {
  title : String
  done : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct Model {
  draft : String
  items : Array[Item]
}

///|
#derive(Debug)
pub(all) enum Msg {
  DraftChanged(String)
  Added
  Toggled(Int32, Bool)
  ClearedDone
}

///|
pub fn update(model : Model, msg : Msg) -> Model {
  match msg {
    DraftChanged(draft) => { ..model, draft, }
    Added =>
      if model.draft == "" {
        model
      } else {
        {
          draft: "",
          items: [..model.items, { title: model.draft, done: false, }],
        }
      }
    Toggled(index, done) =>
      {
        ..model,
        items: model.items.mapi(fn(i, item) {
          if i == index {
            { ..item, done, }
          } else {
            item
          }
        }),
      }
    ClearedDone =>
      { ..model, items: model.items.filter(fn(item) { !item.done }), }
  }
}

///|
/// The list fills: the count, the field and the button stay in view, and the
/// items scroll between them.
pub fn view(model : Model) -> @tide.Node[Msg] {
  let left = model.items.filter(fn(item) { !item.done }).length()
  @tide.column(spacing=12, [
    @tide.text("\{left} left", key="count"),
    @tide.row(spacing=8, [
      @tide.text_field(
        model.draft,
        label="New item",
        placeholder="What needs doing?",
        on_input=fn(value) { DraftChanged(value) },
        key="draft",
      ),
      @tide.button("Add", on_tap=Added, key="add"),
    ]),
    @tide.list(
      model.items.mapi(fn(i, item) {
        @tide.toggle(item.title, on=item.done, on_switch=fn(done) {
          Toggled(i, done)
        })
      }),
      fill=true,
      key="items",
    ),
    @tide.button("Clear done", on_tap=ClearedDone, key="clear"),
  ])
}

///|
pub let app : @tide.App[Model, Msg] = {
  init: { draft: "", items: [], },
  update,
  view,
}
