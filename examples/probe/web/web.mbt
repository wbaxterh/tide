///|
/// The one running probe, for `scripts/replay.mjs`. The same two functions
/// every host calls.
let runtime : @tide.Runtime[@probe.Model, @probe.Msg] = @tide.Runtime::start(
  @probe.app,
  effects=@probe.effects,
)

///|
#export_name("first_frame")
pub fn first_frame() -> String {
  runtime.first_frame()
}

///|
#export_name("handle")
pub fn handle(request : String) -> String {
  runtime.handle(request)
}
