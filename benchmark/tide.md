Write MoonBit 1.0 RC1. The package already imports wbaxterh/tide as @tide.
Define pub(all) struct Model, pub(all) enum Msg and
pub let app : @tide.App[Model, Msg] = { init: ..., update, view }.
Use pure update and view functions. Separate declarations with ///|.
Use Int32, Array[T], #derive(Eq) before types if needed, and "\{n}" for
interpolation. Use key= for IDs, on_input=fn(s) { Draft(s) } for input,
on_tap=Add for a button. The host supplies the runtime. Relevant signatures:
