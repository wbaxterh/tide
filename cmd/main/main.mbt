///|
/// Prints what a native renderer would receive: the first screen, then
/// the patches for two user actions. Run with `moon run cmd/main`.
fn main {
  let rt = @tide.Runtime::start(@todo.app)
  println(ToJson::to_json(rt.element()).stringify())
  println(
    ToJson::to_json(rt.send(@todo.DraftChanged("Wax the board"))).stringify(),
  )
  println(ToJson::to_json(rt.send(@todo.Added)).stringify())
}
