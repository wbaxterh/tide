///|
test "the generated puzzle is stable and has one solution" {
  let puzzle = @sudoku.generate(1)
  inspect(
    @sudoku.board_text(puzzle),
    content=(
      #|.2...96..
      #|1..5.294.
      #|3.4....57
      #|2.1.95..6
      #|..3.2.5..
      #|9...6.812
      #|51..47.6.
      #|..62...94
      #|47.......
      #|
    ),
  )
  assert_eq(puzzle.filter(fn(cell) { cell != 0 }).length(), 36)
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
  assert_eq(rt.read("status"), "45 to go")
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
  assert_eq(rt.read("status"), "45 to go")
}
