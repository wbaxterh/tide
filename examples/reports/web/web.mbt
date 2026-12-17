///|
let runtime : @tide.Runtime[@tide.Remote[Array[@reports.Report]], @reports.Msg] = @tide.Runtime::start(
  @reports.app,
  effects=@reports.effects,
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
