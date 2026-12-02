///|
test "the generated puzzle is stable and has one solution" {
  let puzzle = @sudoku.generate(1, clues=40)
  inspect(
    @sudoku.board_text(puzzle),
    content=(
      #|.2...96..
      #|1..5.294.
      #|3.48...57
      #|2.1.95..6
      #|..312.5..
      #|9...64812
      #|51..47.6.
      #|..62...94
      #|47.6.....
      #|
    ),
  )
  assert_eq(puzzle.filter(fn(cell) { cell != 0 }).length(), 40)
  assert_true(@sudoku.is_unique(puzzle))
}

///|
test "different seeds give different puzzles" {
  assert_true(@sudoku.generate(1) != @sudoku.generate(2))
}

///|
test "a clashing digit is flagged, erasing clears it" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let model = rt.model()
  let empty = model.cells.search(0).unwrap()
  let row = empty / 9
  let clash = for c in 0..<9 {
    if model.cells[row * 9 + c] != 0 {
      break model.cells[row * 9 + c]
    }
  } nobreak {
    fail("row has no given")
  }
  rt.tap("cell-\{empty}")
  assert_eq(rt.tone_of("cell-\{empty}"), "accent")
  rt.tap("digit-\{clash}")
  assert_eq(rt.tone_of("cell-\{empty}"), "danger")
  rt.tap("erase")
  assert_eq(rt.read("cell-\{empty}"), "")
  assert_eq(rt.tone_of("cell-\{empty}"), "accent")
}

///|
test "given cells cannot be overwritten" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let given = rt.model().puzzle.search_by(fn(cell) { cell != 0 }).unwrap()
  let before = rt.read("cell-\{given}")
  rt.tap("cell-\{given}")
  rt.tap("erase")
  assert_eq(rt.read("cell-\{given}"), before)
}

///|
test "entering the solution wins the game" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let solution = @sudoku.solve(rt.model().puzzle).unwrap()
  assert_eq(rt.read("status"), "41 to go")
  for index in 0..<81 {
    if rt.model().puzzle[index] == 0 {
      rt.tap("cell-\{index}")
      rt.tap("digit-\{solution[index]}")
    }
  }
  assert_eq(rt.read("status"), "Solved")
  assert_true(@sudoku.is_solved(rt.model()))
}

///|
test "new game deals a different puzzle" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let first = rt.model().puzzle
  rt.tap("new-game")
  assert_true(rt.model().puzzle != first)
  assert_eq(rt.read("status"), "41 to go")
}

///|
/// The first empty cell and a digit the rules allow there.
fn open_move(model : @sudoku.Model) -> (Int32, Int32) {
  let index = model.cells.search(0).unwrap()
  let digit = @sudoku.solve(model.puzzle).unwrap()[index]
  (index, digit)
}

///|
test "notes pencil digits in and out without filling the cell" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let (index, _) = open_move(rt.model())
  rt.tap("cell-\{index}")
  rt.switch("notes", true)
  rt.tap("digit-3")
  rt.tap("digit-7")
  assert_eq(rt.read("cell-\{index}"), "37")
  assert_eq(rt.model().cells[index], 0)
  rt.tap("digit-3")
  assert_eq(rt.read("cell-\{index}"), "7")
}

///|
test "placing a digit clears that note from its row, column and box" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let (index, digit) = open_move(rt.model())
  let row = index / 9
  let neighbour = for c in 0..<9 {
    let other = row * 9 + c
    if other != index && rt.model().cells[other] == 0 {
      break other
    }
  } nobreak {
    fail("row has one empty cell")
  }
  rt.switch("notes", true)
  rt.tap("cell-\{neighbour}")
  rt.tap("digit-\{digit}")
  assert_eq(rt.read("cell-\{neighbour}"), digit.to_string())
  rt.switch("notes", false)
  rt.tap("cell-\{index}")
  rt.tap("digit-\{digit}")
  assert_eq(rt.read("cell-\{neighbour}"), "")
}

///|
test "undo steps back one move at a time" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let start = rt.model().cells
  let (index, digit) = open_move(rt.model())
  rt.tap("undo")
  assert_eq(rt.model().cells, start)
  rt.tap("cell-\{index}")
  rt.tap("digit-\{digit}")
  rt.tap("erase")
  rt.tap("undo")
  assert_eq(rt.read("cell-\{index}"), digit.to_string())
  rt.tap("undo")
  assert_eq(rt.model().cells, start)
}

///|
test "each difficulty deals a unique puzzle with fewer givens" {
  let rt = @tide.Runtime::start(@sudoku.app)
  assert_eq(rt.tone_of("level-Easy"), "accent")
  rt.tap("level-Hard")
  assert_eq(rt.tone_of("level-Hard"), "accent")
  let hard = rt.model().puzzle
  assert_eq(hard.filter(fn(cell) { cell != 0 }).length(), 28)
  assert_true(@sudoku.is_unique(hard))
  rt.tap("new-game")
  assert_eq(rt.model().difficulty, Hard)
  rt.tap("level-Medium")
  assert_eq(rt.read("status"), "47 to go")
}
