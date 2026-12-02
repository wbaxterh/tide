///|
/// The one running game. A native host calls `moonbit_init()` once, then
/// the two functions below. Everything crosses as UTF-8 JSON.
let runtime : @tide.Runtime[@sudoku.Model, @sudoku.Msg] = @tide.Runtime::start(
  @sudoku.app,
  effects=@sudoku.effects,
)

///|
/// The first screen and its version.
#export_name("tide_first_frame")
pub fn first_frame() -> Bytes {
  @utf8.encode(runtime.first_frame())
}

///|
/// One event in, one reply out. See `Runtime::handle` for the format.
#export_name("tide_handle")
pub fn handle(request : Bytes) -> Bytes {
  let text = @utf8.decode(request) catch {
    _ => return @utf8.encode("{\"error\":\"bad request: not UTF-8\"}")
  }
  @utf8.encode(runtime.handle(text))
}
