///|
#derive(Eq, Debug)
pub(all) struct Model {
  seed : Int32
  puzzle : Array[Int32]
  cells : Array[Int32]
  selected : Int32?
}

///|
pub(all) enum Msg {
  CellTapped(Int32)
  DigitTapped(Int32)
  EraseTapped
  NewGameTapped
}

///|
pub fn new_game(seed : Int32) -> Model {
  let puzzle = generate(seed)
  { seed, puzzle, cells: puzzle.copy(), selected: None, }
}

///|
pub fn update(model : Model, msg : Msg) -> Model {
  match msg {
    CellTapped(index) => { ..model, selected: Some(index), }
    DigitTapped(digit) => write(model, digit)
    EraseTapped => write(model, 0)
    NewGameTapped => new_game(model.seed + 1)
  }
}

///|
/// Puts `digit` in the selected cell. Cells the puzzle came with never change.
fn write(model : Model, digit : Int32) -> Model {
  match model.selected {
    Some(index) if model.puzzle[index] == 0 => {
      let cells = model.cells.copy()
      cells[index] = digit
      { ..model, cells, }
    }
    _ => model
  }
}

///|
pub fn is_solved(model : Model) -> Bool {
  for i in 0..<81 {
    if model.cells[i] == 0 || conflicts(model.cells, i) {
      return false
    }
  }
  true
}

///|
fn status(model : Model) -> String {
  if is_solved(model) {
    return "Solved"
  }
  let empty = model.cells.filter(fn(cell) { cell == 0 }).length()
  "\{empty} to go"
}

///|
fn cell(model : Model, index : Int32) -> @tide.Node[Msg] {
  let digit = model.cells[index]
  let label = if digit == 0 { "" } else { digit.to_string() }
  let tone : @tide.Tone = if conflicts(model.cells, index) {
    Danger
  } else if model.selected == Some(index) {
    Accent
  } else if model.puzzle[index] != 0 {
    Strong
  } else {
    Plain
  }
  @tide.button(label, on_tap=CellTapped(index), tone~, key="cell-\{index}")
}

///|
pub fn view(model : Model) -> @tide.Node[Msg] {
  let rows = Array::makei(9, fn(r) {
    @tide.row(Array::makei(9, fn(c) { cell(model, r * 9 + c) }))
  })
  let pad = Array::makei(9, fn(i) {
    let digit = i + 1
    @tide.button(
      digit.to_string(),
      on_tap=DigitTapped(digit),
      key="digit-\{digit}",
    )
  })
  @tide.column(spacing=12, [
    @tide.text("Sudoku", tone=Strong),
    @tide.text(status(model), key="status"),
    @tide.column(rows, key="board"),
    @tide.row(pad, key="pad"),
    @tide.row(spacing=8, [
      @tide.button("Erase", on_tap=EraseTapped, key="erase"),
      @tide.button("New game", on_tap=NewGameTapped, key="new-game"),
    ]),
  ])
}

///|
pub let app : @tide.App[Model, Msg] = { init: new_game(1), update, view, }

///|
/// Nine lines of nine characters, `.` for an empty cell.
pub fn board_text(cells : Array[Int32]) -> String {
  let out = StringBuilder()
  for r in 0..<9 {
    for c in 0..<9 {
      let digit = cells[r * 9 + c]
      out.write_string(if digit == 0 { "." } else { digit.to_string() })
    }
    out.write_string("\n")
  }
  out.to_string()
}
