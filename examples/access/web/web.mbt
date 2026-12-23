///|
/// The one running app, for a browser host. The same two functions the
/// native library exports, with strings in place of bytes.
let runtime : @tide.Runtime[@starter.Model, @starter.Msg] = @tide.Runtime::start(
  @starter.app,
  effects=@starter.effects,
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
