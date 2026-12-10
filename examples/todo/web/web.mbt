///|
/// The one running to-do list, for a browser host. The same two functions the
/// native library exports, with strings in place of bytes.
let runtime : @tide.Runtime[@todo.Model, @todo.Msg] = @tide.Runtime::start(
  @todo.app,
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
