///|
let runtime : @tide.Runtime[@budget.Model, @budget.Msg] = @tide.Runtime::start(
  @budget.app,
  effects=@budget.effects,
)

///|
#export_name("tide_first_frame")
pub fn first_frame() -> Bytes {
  @utf8.encode(runtime.first_frame())
}

///|
#export_name("tide_handle")
pub fn handle(request : Bytes) -> Bytes {
  let text = @utf8.decode(request) catch {
    _ => return @utf8.encode("{\"error\":\"bad request: not UTF-8\"}")
  }
  @utf8.encode(runtime.handle(text))
}
