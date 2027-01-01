///|
/// Whether `digit` can go at `index` without breaking a rule. The proved
/// `@rules.can_place` does the checking.
fn allowed(board : FixedArray[Int32], index : Int32, digit : Int32) -> Bool {
  let row = index / 9
  let col = index % 9
  @rules.can_place(board, row, col, row / 3, col / 3, digit)
}

///|
/// Counts solutions of `board`, stopping at `limit`. Restores the board.
fn count_solutions(board : FixedArray[Int32], limit : Int32) -> Int32 {
  let mut empty = -1
  for i in 0..<81 {
    if board[i] == 0 {
      empty = i
      break
    }
  }
  if empty < 0 {
    return 1
  }
  let mut found = 0
  for digit in 1..<10 {
    if allowed(board, empty, digit) {
      board[empty] = digit
      found = found + count_solutions(board, limit - found)
      board[empty] = 0
      if found >= limit {
        break
      }
    }
  }
  found
}

///|
fn fill(board : FixedArray[Int32]) -> Bool {
  for i in 0..<81 {
    if board[i] == 0 {
      for digit in 1..<10 {
        if allowed(board, i, digit) {
          board[i] = digit
          if fill(board) {
            return true
          }
          board[i] = 0
        }
      }
      return false
    }
  }
  true
}

///|
/// The solved grid for `cells`, if there is one.
pub fn solve(cells : Array[Int32]) -> Array[Int32]? {
  let board = FixedArray::from_array(cells)
  if fill(board) {
    Some(Array::makei(81, fn(i) { board[i] }))
  } else {
    None
  }
}

///|
/// True when `cells` has exactly one solution.
pub fn is_unique(cells : Array[Int32]) -> Bool {
  count_solutions(FixedArray::from_array(cells), 2) == 1
}

///|
/// True when the digit at `index` also appears in its row, column or box.
pub fn conflicts(cells : Array[Int32], index : Int32) -> Bool {
  let digit = cells[index]
  if digit == 0 {
    return false
  }
  let board = FixedArray::from_array(cells)
  board[index] = 0
  !allowed(board, index, digit)
}

///|
priv struct Rng {
  mut state : Int64
}

///|
fn Rng::below(self : Rng, bound : Int32) -> Int32 {
  self.state = (self.state * 1103515245L + 12345L) & 0x7fffffffL
  ((self.state >> 8) % bound.to_int64()).to_int()
}

///|
fn Rng::shuffle(self : Rng, items : Array[Int32]) -> Unit {
  for i = items.length() - 1; i > 0; i = i - 1 {
    let j = self.below(i + 1)
    let held = items[i]
    items[i] = items[j]
    items[j] = held
  }
}

///|
/// Row or column order that keeps every band (or stack) together.
fn Rng::lines(self : Rng) -> Array[Int32] {
  let groups = [0, 1, 2]
  self.shuffle(groups)
  let out = []
  for group in groups {
    let within = [0, 1, 2]
    self.shuffle(within)
    for line in within {
      out.push(group * 3 + line)
    }
  }
  out
}

///|
/// A puzzle with one solution. The same seed always gives the same puzzle.
pub fn generate(seed : Int32, clues~ : Int32 = 36) -> Array[Int32] {
  let (puzzle, _) = deal(seed, clues)
  puzzle
}

///|
/// Keep the completed grid before removing clues. No solving during taps.
fn completed_grid(rng : Rng) -> Array[Int32] {
  let digits = [1, 2, 3, 4, 5, 6, 7, 8, 9]
  rng.shuffle(digits)
  let rows = rng.lines()
  let cols = rng.lines()
  let cells = Array::make(81, 0)
  for r in 0..<9 {
    for c in 0..<9 {
      let source = rows[r]
      cells[r * 9 + c] = digits[(3 * (source % 3) + source / 3 + cols[c]) % 9]
    }
  }
  cells
}

///|
/// The seed is a high-water mark across levels. Every earlier seed was
/// dealt or skipped as a duplicate. Recreate only the completed grids,
/// never the expensive clue removal. Keep this ordering stable for saves.
fn appeared_before(solution : Array[Int32], seed : Int32) -> Bool {
  for earlier in 1..<seed {
    if completed_grid(Rng::{ state: earlier.to_int64() + 1L, }) == solution {
      return true
    }
  }
  false
}

///|
fn deal(seed : Int32, clues : Int32) -> (Array[Int32], Array[Int32]) {
  let rng = Rng::{ state: seed.to_int64() + 1L, }
  let solution = completed_grid(rng)
  let cells = solution.copy()
  let order = Array::makei(81, fn(i) { i })
  rng.shuffle(order)
  let mut filled = 81
  for index in order {
    if filled <= clues {
      break
    }
    let held = cells[index]
    cells[index] = 0
    if is_unique(cells) {
      filled = filled - 1
    } else {
      cells[index] = held
    }
  }
  (cells, solution)
}
