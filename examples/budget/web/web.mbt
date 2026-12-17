///|
let runtime : @tide.Runtime[@budget.Model, @budget.Msg] = @tide.Runtime::start(
  @budget.app,
  effects=@budget.effects,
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
