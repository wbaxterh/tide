///|
/// A small form built from the same field twice. Only the draft changes
/// until both fields pass. A successful save sets the next reset point.
#derive(Debug)
pub(all) struct Model {
  name : @tide.Field
  limit : @tide.Field
  plum : Bool
  saved : Bool
  confirming : Bool
  history : Array[Entry]
  routes : @tide.Stack[Route]
  loading : Bool
  failed : Bool
}

///|
#derive(Debug, @json.ToJson, @json.FromJson)
pub(all) struct Entry {
  name : String
  limit : String
}

///|
#derive(Debug)
pub(all) enum Route {
  Editor
  History
  Detail(Entry)
}

///|
#derive(Debug)
pub(all) enum Msg {
  Name(String)
  Limit(String)
  Save
  Reset
  Discard(Bool)
  Choose(Bool)
  Open(Route)
  Back
  Loaded(Result[Array[Entry]?, String])
}

///|
let ocean : @tide.PageStyle = @tide.ocean()

///|
let plum_theme : @tide.Theme = {
  light: {
    accent: 0x763780,
    on_accent: 0xFFFFFF,
    card: 0xFFF9FF,
    border: 0xDECAE6,
  },
  dark: {
    accent: 0xE6ACF4,
    on_accent: 0x301638,
    card: 0x291E36,
    border: 0x594366,
  },
  radius: 8,
}

///|
let plum : @tide.PageStyle = {
  theme: plum_theme,
  light: { background: 0xF6EFF8, ink: 0x2B1831, muted: 0x69506D, },
  dark: { background: 0x191120, ink: 0xF8EAFB, muted: 0xCDB9D0, },
  gap: 12,
  inset: 14,
  type_scale: 1.1,
}

///|
fn amount(s : String) -> String? {
  if s.length() == 0 || s.length() > 6 || s[0].to_int() == 48 {
    return Some("Enter a whole number from 1 to 999999.")
  }
  for i = 0; i < s.length(); i = i + 1 {
    let digit = s[i].to_int()
    if digit < 48 || digit > 57 {
      return Some("Use digits only.")
    }
  }
  None
}

///|
fn draft(name : String, limit : String, plum : Bool) -> Model {
  {
    name: @tide.Field::required(name, "Enter a category."),
    limit: @tide.Field::new(limit, validate=amount),
    plum,
    saved: false,
    confirming: false,
    history: [],
    routes: @tide.Stack::new(Editor),
    loading: false,
    failed: false,
  }
}

///|
fn update(m : Model, msg : Msg) -> Model {
  if m.loading {
    return match msg {
      Loaded(Ok(Some(history))) if !history.is_empty() => {
        for entry in history {
          if entry.name.trim().is_empty() || amount(entry.limit) is Some(_) {
            return { ..m, loading: false, failed: true, }
          }
        }
        let last = history[0]
        { ..draft(last.name, last.limit, false), history, }
      }
      Loaded(Err(_)) => { ..m, loading: false, failed: true, }
      Loaded(_) => { ..m, loading: false, }
      _ => m
    }
  }
  if m.failed {
    return m
  }
  if m.confirming {
    return match msg {
      Discard(true) =>
        {
          ..m,
          name: m.name.reset(),
          limit: m.limit.reset(),
          saved: false,
          confirming: false,
        }
      Discard(false) => { ..m, confirming: false, }
      _ => m
    }
  }
  match msg {
    Loaded(_) => m
    Open(route) => { ..m, routes: m.routes.push(route), }
    Back => { ..m, routes: m.routes.pop(), }
    Choose(plum) => { ..m, plum, }
    Name(s) => { ..m, name: m.name.edit(s), saved: false, }
    Limit(s) => { ..m, limit: m.limit.edit(s), saved: false, }
    Reset => { ..m, confirming: true, }
    Discard(_) => m
    Save => {
      let name = m.name.check()
      let limit = m.limit.check()
      if name.error is Some(_) || limit.error is Some(_) {
        { ..m, name, limit, saved: false, }
      } else {
        let entry : Entry = {
          name: name.value.trim().to_owned(),
          limit: limit.value,
        }
        let history = [entry, ..m.history]
        if history.length() > 10 {
          ignore(history.pop())
        }
        { ..draft(entry.name, entry.limit, m.plum), history, saved: true, }
      }
    }
  }
}

///|
fn view(m : Model) -> @tide.Node[Msg] {
  let style = if m.plum { plum } else { ocean }
  if m.loading {
    return @tide.text("Loading budget")
  }
  if m.failed {
    return @tide.page("Monthly budget", [
      @tide.notice(
        "Could not load budget",
        "Your stored data was not changed. Try reopening the app.",
        tone=Danger,
        key="load-error",
      ),
    ])
  }
  let depth = m.routes.depth
  if m.routes.top is Detail(entry) {
    return @tide.page(
      "Saved budget",
      [@tide.summary_card(entry.name, "$\{entry.limit}", key="saved-limit")],
      style~,
      depth~,
      back=("back", "Back to history", Back),
      subtitle="Monthly spending limit",
    )
  }
  if m.routes.top is History {
    let rows = m.history.mapi(fn(i, entry) {
      @tide.data_row(entry.name, "$\{entry.limit}", key="save-\{i}", actions=[
        @tide.action(
          "View \{entry.name}",
          key="detail-\{i}",
          variant=Ghost,
          on_tap=Open(Detail(entry)),
        ),
      ])
    })
    if rows.is_empty() {
      rows.push(
        @tide.empty_state(
          "No saves yet", "Save a budget to see your last ten changes here.",
        ),
      )
    }
    return @tide.page(
      "Recent saves",
      rows,
      style~,
      depth~,
      back=("back", "Back to budget", Back),
      subtitle="Newest first · Up to 10 saves",
    )
  }
  let dirty = m.name.dirty() || m.limit.dirty()
  let content : Array[@tide.Node[Msg]] = [
    @tide.summary_card(
      m.name.initial,
      "$\{m.limit.initial}",
      label_key="category",
      key="total",
      footer=[
        @tide.badge(
          if m.saved {
            "Changes saved"
          } else if dirty {
            "Unsaved changes"
          } else {
            "Current spending limit"
          },
          key="status",
        ),
      ],
    ),
    @tide.form_card(
      "Edit budget",
      [
        @tide.form_field(m.name, label="Category", key="name", on_input=fn(s) {
          Name(s)
        }),
        @tide.form_field(
          m.limit,
          label="Monthly limit",
          key="limit",
          help="Whole dollars, up to six digits.",
          on_input=fn(s) { Limit(s) },
        ),
      ],
      actions=[
        @tide.action(
          "Reset",
          key="reset",
          on_tap=Reset,
          variant=Outline,
          disabled=!dirty,
        ),
        @tide.action("Save", key="save", on_tap=Save),
      ],
    ),
    @tide.text("Theme", style=Section),
    @tide.selector(
      [("ocean", "Ocean", Choose(false)), ("plum", "Plum", Choose(true))],
      selected=if m.plum { "plum" } else { "ocean" },
    ),
  ]
  if m.name.checked && (m.name.error is Some(_) || m.limit.error is Some(_)) {
    content.push(
      @tide.notice(
        "Budget not saved",
        "Correct the marked fields and save again.",
        tone=Danger,
        key="warning",
      ),
    )
  }
  if m.confirming {
    content.push(
      @tide.confirm(
        "Discard changes?",
        "Your saved budget will stay the same.",
        cancel=("keep", "Keep editing", Discard(false)),
        confirm=("discard", "Discard", Discard(true)),
      ),
    )
  }
  @tide.page(
    "Monthly budget",
    content,
    style~,
    depth~,
    trailing=("history", "Recent saves", Open(History)),
  )
}

///|
pub let app : @tide.App[Model, Msg] = {
  init: { ..draft("Groceries", "450", false), loading: true, },
  update,
  view,
}

///|
pub let effects : @tide.Effects[Model, Msg] = @tide.persist(
  "budget.v1",
  restore=fn(data) { Loaded(data) },
  save=fn(m, msg) {
    if msg is Save && m.saved && !m.confirming {
      Some(m.history)
    } else {
      None
    }
  },
)
