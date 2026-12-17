///|
/// A typed draft over an ordered collection. Only accepted saves and
/// deletes set `changed` for the current editor update.
pub struct Editor[T, D] {
  records : Collection[T]
  draft : D?
  error : String?
  changed : Bool
  priv original : String?
}

///|
/// Wrap these messages in the app's own message type. Deliver Loaded
/// from `persist` when the editor starts with `waiting=true`.
pub(all) enum EditEvent[T, D] {
  Loaded(Result[Array[T]?, String])
  Create
  Edit(String)
  Delete(String)
  Change(D)
  Cancel
  Submit
}

///|
/// A labeled text input or a selector. Each setter returns a new draft.
/// Use unique input and option keys. The page reserves heading, new,
/// cancel, save, error and the row:, edit: and delete: prefixes.
pub(all) enum Input[D] {
  InputText(String, String, String, (String) -> D)
  Choices(String, Array[(String, String)], String, (String) -> D)
}

///|
/// Start on the list. Use an immutable record type and immutable draft.
///
/// ```mbt check
/// test {
///   let e : @tide.Editor[String, String] = @tide.Editor::new(fn(s) { s })
///   assert_true(e.records.ready)
///   assert_eq(e.draft, None)
/// }
/// ```
pub fn[T, D] Editor::new(
  key : (T) -> String,
  waiting~ : Bool = false,
  valid~ : (T) -> Bool = fn(_) { true },
) -> Editor[T, D] {
  {
    records: Collection::new(key, waiting~, valid~),
    draft: None,
    original: None,
    error: None,
    changed: false,
  }
}

///|
/// Handle one event in update. `fill` receives None for a new record.
/// Return Err from `parse` to keep the draft and display a message.
/// In the save callback of `persist`, check both the editor message and
/// `changed` before returning `records.snapshot()`.
///
/// ```mbt check
/// test {
///   let e : @tide.Editor[String, String] = @tide.Editor::new(fn(s) { s })
///   let opened = e.update(Create, fill=fn(x) { x.unwrap_or("") }, parse=fn(s) {
///     Ok(s)
///   })
///   assert_eq(opened.draft, Some(""))
/// }
/// ```
pub fn[T, D] Editor::update(
  self : Editor[T, D],
  event : EditEvent[T, D],
  fill~ : (T?) -> D,
  parse~ : (D) -> Result[T, String],
  conflict~ : String = "Invalid",
) -> Editor[T, D] {
  let e = { ..self, changed: false, }
  if event is Loaded(result) {
    return { ..e, records: e.records.restore(result), }
  }
  if !e.records.ready {
    return e
  }
  match (e.draft, event) {
    (None, Create) => { ..e, draft: Some(fill(None)), }
    (None, Edit(id)) => {
      guard e.records.get(id) is Some(item) else { return e }
      { ..e, original: Some(id), draft: Some(fill(Some(item))), }
    }
    (None, Delete(id)) => {
      guard e.records.get(id) is Some(_) else { return e }
      { ..e, records: e.records.remove(id), changed: true, }
    }
    (Some(_), Change(next)) => { ..e, draft: Some(next), error: None, }
    (Some(_), Cancel) => { ..e, draft: None, original: None, error: None, }
    (Some(d), Submit) =>
      match parse(d) {
        Err(reason) => { ..e, error: Some(reason), }
        Ok(item) =>
          match e.records.save(item, e.original) {
            None => { ..e, error: Some(conflict), }
            Some(records) =>
              {
                records,
                changed: true,
                draft: None,
                original: None,
                error: None,
              }
          }
      }
    _ => e
  }
}

///|
/// Render the list or its editor. Controls and filters affect only the list.
/// `fields` describes the current draft; `send` wraps events for update.
///
/// ```mbt check
/// test {
///   let e : @tide.Editor[String, String] = @tide.Editor::new(fn(s) { s })
///   let screen = e.page("Notes", fn(event) { event }, describe=fn(s) { s }, fields=fn(
///     s,
///   ) {
///     [InputText("note", "Note", s, fn(next) { next })]
///   })
///   assert_true(screen.lower().find(fn(n) { n.key == Some("new") }) is Some(_))
/// }
/// ```
pub fn[T, D, Msg] Editor::page(
  self : Editor[T, D],
  title : String,
  send : (EditEvent[T, D]) -> Msg,
  describe~ : (T) -> String,
  fields~ : (D) -> Array[Input[D]],
  visible~ : (T) -> Bool = fn(_) { true },
  controls~ : Array[Node[Msg]] = [],
  style~ : PageStyle = ocean(),
  empty~ : String = "No matching records",
) -> Node[Msg] {
  if self.draft is Some(d) {
    let nodes = []
    for field in fields(d) {
      match field {
        InputText(key, label, value, set) =>
          nodes.push(
            text_field(value, key~, label~, on_input=fn(s) {
              send(Change(set(s)))
            }),
          )
        Choices(label, options, selected, set) => {
          nodes.push(text(label))
          nodes.push(
            selector(
              options.map(fn(pair) {
                (pair.0, pair.1, send(Change(set(pair.0))))
              }),
              selected~,
            ),
          )
        }
      }
    }
    let heading = if self.original is Some(_) { "Edit" } else { "New" }
    return edit_page(
      heading,
      nodes,
      cancel=send(Cancel),
      save=send(Submit),
      error=self.error.unwrap_or(""),
      style~,
    )
  }
  if !self.records.ready {
    let status = if self.records.error is Some(_) {
      "Could not load records"
    } else {
      "Loading"
    }
    return page(
      title,
      [text(status, key="status")],
      title_key="heading",
      style~,
    )
  }
  let nodes = [..controls, action("New", key="new", on_tap=send(Create))]
  let rows = self.records.filter(visible)
  if rows.is_empty() {
    nodes.push(empty_state(empty, "Choose New to add a record."))
  }
  for item in rows {
    let id = (self.records.key)(item)
    let label = describe(item)
    nodes.push(
      card([
        text(label, key="row:\{id}"),
        row(
          [
            action(
              "Edit",
              variant=Outline,
              key="edit:\{id}",
              spoken="Edit \{label}",
              on_tap=send(Edit(id)),
            ),
            action(
              "Delete",
              key="delete:\{id}",
              spoken="Delete \{label}",
              variant=Destructive,
              on_tap=send(Delete(id)),
            ),
          ],
          spacing=8,
        ),
      ]),
    )
  }
  page(title, nodes, title_key="heading", style~)
}
