///|
/// The one running game, for a browser host. The same two functions the
/// native library exports, with strings in place of bytes.
let runtime : @tide.Runtime[@sudoku.Model, @sudoku.Msg] = @tide.Runtime::start(
  @sudoku.app,
  effects=@sudoku.effects,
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
