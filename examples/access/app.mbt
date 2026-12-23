///|
pub type Model = @tide.PermissionStatus?

///|
#derive(Debug)
pub(all) enum Msg {
  Check
  Request
  Answer(@tide.PermissionStatus)
}

///|
pub let app : @tide.App[Model, Msg] = {
  init: None,
  update: fn(_, msg) {
    match msg {
      Answer(status) => Some(status)
      Check | Request => None
    }
  },
  view: fn(model) {
    let label = match model {
      None => "Checking..."
      Some(Granted) => "Allowed"
      Some(Limited) => "Limited access"
      Some(Denied) => "Not allowed"
      Some(Restricted) => "Restricted"
      Some(Unavailable) => "Unavailable"
      Some(Busy) => "Another request is open"
    }
    @tide.page("Contacts", subtitle="Permission demo", [
      @tide.card([
        @tide.text(label, key="status", style=Title),
        @tide.text("This demo checks access without reading your contacts."),
      ]),
      @tide.action(
        "Request access",
        key="request",
        on_tap=Request,
        disabled=match model {
          Some(Denied) => false
          _ => true
        },
      ),
      @tide.action(
        "Check again",
        key="check",
        variant=Outline,
        on_tap=Check,
        disabled=model is None,
      ),
    ])
  },
}

///|
fn contacts(request : Bool) -> @tide.Call[Msg] {
  @tide.permission(Contacts, request~, reply=fn(status) { Answer(status) })
}

///|
pub let effects : @tide.Effects[Model, Msg] = {
  at_start: [contacts(false)],
  after: fn(_, msg) {
    match msg {
      Request => [contacts(true)]
      Check => [contacts(false)]
      Answer(_) => []
    }
  },
  listen: fn(_) { [] },
}
