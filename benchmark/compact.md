MoonBit 1.0 RC1, @tide imported. Separate declarations with ///|.
pub(all) struct Model, pub(all) enum Msg
pub let app : @tide.App[Model, Msg] = { init: { ... }, update, view }
init is a Model value. Never declare fn init.
Pure update(Model, Msg) -> Model. view(Model) -> @tide.Node[Msg].
Use Int32, Array[T], "\{n}", s.trim().to_owned().
Widgets: @tide.column([nodes]), @tide.row([nodes]), @tide.list(rows),
@tide.text(s, key=id), @tide.button(s, key=id, on_tap=Add),
@tide.text_field(s, key=id, on_input=fn(s) { Draft(s) }).
