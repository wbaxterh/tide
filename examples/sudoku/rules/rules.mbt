///|
/// S-08: starting from a blank or correct square, a rejected move cannot
/// change the square, and any nonempty result agrees with the answer.
pub fn checked_digit(
  previous : Int32,
  proposed : Int32,
  answer : Int32,
) -> Int32 where {
  proof_require: previous == 0 || previous == answer,
  proof_ensure: result => result == 0 || result == answer,
  proof_ensure: result => {
    proposed == 0 || proposed == answer || result == previous
  },
  proof_ensure: result => {
    (proposed != 0 && proposed != answer) || result == proposed
  },
} {
  if proposed == 0 || proposed == answer {
    proposed
  } else {
    previous
  }
}

///|
/// Column of the first cell in `row` that holds `digit`.
pub fn find_in_row(
  board : FixedArray[Int32],
  row : Int32,
  digit : Int32,
) -> Int32? where {
  proof_require: is_board(board),
  proof_require: in_nine(row),
  proof_ensure: result => row_search_ok(board, row, digit, result),
} {
  for c = 0; c < 9; {
    if board[row * 9 + c] == digit {
      break Some(c)
    } else {
      continue c + 1
    }
  } nobreak {
    None
  } where {
    proof_invariant: 0 <= c,
    proof_invariant: c <= 9,
    proof_invariant: ∀ k : Int32,
      0 <= k && k < c → board[row * 9 + k] != digit,
    proof_yield: res => row_search_ok(board, row, digit, res),
  }
}

///|
/// Row of the first cell in `col` that holds `digit`.
pub fn find_in_col(
  board : FixedArray[Int32],
  col : Int32,
  digit : Int32,
) -> Int32? where {
  proof_require: is_board(board),
  proof_require: in_nine(col),
  proof_ensure: result => col_search_ok(board, col, digit, result),
} {
  for r = 0; r < 9; {
    if board[r * 9 + col] == digit {
      break Some(r)
    } else {
      continue r + 1
    }
  } nobreak {
    None
  } where {
    proof_invariant: 0 <= r,
    proof_invariant: r <= 9,
    proof_invariant: ∀ k : Int32,
      0 <= k && k < r → board[k * 9 + col] != digit,
    proof_yield: res => col_search_ok(board, col, digit, res),
  }
}

///|
/// Index of the first cell in a 3x3 box that holds `digit`.
pub fn find_in_box(
  board : FixedArray[Int32],
  band : Int32,
  stack : Int32,
  digit : Int32,
) -> Int32? where {
  proof_require: is_board(board),
  proof_require: in_three(band),
  proof_require: in_three(stack),
  proof_ensure: result => box_search_ok(board, band, stack, digit, result),
} {
  for i = 0; i < 3; {
    let found = find_in_box_row(board, band, stack, digit, i)
    match found {
      Some(index) => break Some(index)
      None => continue i + 1
    }
  } nobreak {
    None
  } where {
    proof_invariant: 0 <= i,
    proof_invariant: i <= 3,
    proof_invariant: ∀ a : Int32,
      ∀ b : Int32,
        0 <= a && a < i && in_three(b) →
        board[(band * 3 + a) * 9 + stack * 3 + b] != digit,
    proof_yield: res => box_search_ok(board, band, stack, digit, res),
  }
}

///|
fn find_in_box_row(
  board : FixedArray[Int32],
  band : Int32,
  stack : Int32,
  digit : Int32,
  i : Int32,
) -> Int32? where {
  proof_require: is_board(board),
  proof_require: in_three(band),
  proof_require: in_three(stack),
  proof_require: in_three(i),
  proof_ensure: result => {
    box_row_search_ok(board, band, stack, digit, i, result)
  },
} {
  for j = 0; j < 3; {
    let index = (band * 3 + i) * 9 + stack * 3 + j
    if board[index] == digit {
      break Some(index)
    } else {
      continue j + 1
    }
  } nobreak {
    None
  } where {
    proof_invariant: 0 <= j,
    proof_invariant: j <= 3,
    proof_invariant: ∀ b : Int32,
      0 <= b && b < j → board[(band * 3 + i) * 9 + stack * 3 + b] != digit,
    proof_yield: res => box_row_search_ok(board, band, stack, digit, i, res),
  }
}

///|
/// True only when `digit` appears nowhere in the row, the column, or the
/// 3x3 box. `band` and `stack` must be the box that holds the cell.
pub fn can_place(
  board : FixedArray[Int32],
  row : Int32,
  col : Int32,
  band : Int32,
  stack : Int32,
  digit : Int32,
) -> Bool where {
  proof_require: is_board(board),
  proof_require: in_nine(row),
  proof_require: in_nine(col),
  proof_require: in_three(band),
  proof_require: in_three(stack),
  proof_ensure: result => {
    result == false || placement_safe(board, row, col, band, stack, digit)
  },
} {
  match find_in_row(board, row, digit) {
    Some(_) => false
    None =>
      match find_in_col(board, col, digit) {
        Some(_) => false
        None =>
          match find_in_box(board, band, stack, digit) {
            Some(_) => false
            None => true
          }
      }
  }
}
