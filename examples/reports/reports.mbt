///|
#derive(@json.FromJson)
pub(all) struct Report {
  beach : String
  swell : String
}

///|
pub(all) enum Msg {
  Load
  Cancel
  Received(Result[Array[Report], String])
}

///|
pub let app : @tide.App[@tide.Remote[Array[Report]], Msg] = {
  init: Loading,
  update: fn(state, msg) {
    match (state, msg) {
      (_, Load) => Loading
      (Loading, Cancel) => Idle
      (Loading, Received(Ok(rows))) => Ready(rows)
      (Loading, Received(Err(reason))) => Failed(reason)
      _ => state
    }
  },
  view: fn(state) {
    @tide.remote_list(
      "Surf report",
      state,
      load=Load,
      cancel=Cancel,
      empty="No reports today",
      row=fn(report) {
        @tide.card([
          @tide.text(report.beach, style=Section),
          @tide.text(report.swell, key=report.beach, tone=Accent, style=Metric),
        ])
      },
    )
  },
}

///|
pub let effects : @tide.Effects[@tide.Remote[Array[Report]], Msg] = {
  at_start: [],
  after: fn(_, _) { [] },
  listen: fn(state) {
    match state {
      Loading =>
        [
          @tide.get_json(
            "http://127.0.0.1:8765/reports",
            headers={ "Accept": "application/json" },
            timeout_ms=30000,
            reply=fn(result) { Received(result) },
          ),
        ]
      _ => []
    }
  },
}
