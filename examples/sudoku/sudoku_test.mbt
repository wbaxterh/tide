///|
test "S-09 skip a repeated solution from an abandoned earlier level after restart" {
  let first = @sudoku.new_game(69234)
  let duplicate = @sudoku.new_game(285169, difficulty=Hard)
  assert_eq(first.solution, duplicate.solution)
  assert_true(first.puzzle != duplicate.puzzle)
  let previous = @sudoku.new_game(285168, difficulty=Hard)
  let resumed = @sudoku.restore(@sudoku.save(previous)).unwrap()
  assert_eq(resumed.puzzle, previous.puzzle)
  let next = @sudoku.update(resumed, NewGameTapped)
  assert_eq(next.seed, 285170)
  assert_true(next.solution != first.solution)
  assert_eq(@sudoku.restore(@sudoku.save(next)).unwrap().puzzle, next.puzzle)
}

///|
test "S-09 new and level changes share a single deal sequence across saves" {
  let mut game = @sudoku.new_game(1)
  let seen = [game.solution]
  for i in 0..<12 {
    let resumed = @sudoku.restore(@sudoku.save(game)).unwrap()
    game = @sudoku.update(
      resumed,
      match i % 4 {
        0 => DifficultyTapped(Medium)
        1 => DifficultyTapped(Hard)
        2 => NewGameTapped
        _ => DifficultyTapped(Easy)
      },
    )
    assert_false(seen.contains(game.solution))
    seen.push(game.solution)
  }
}

///|
test "S-08 Galaxy Easy: a plausible 8 and a clashing 9 cannot take progress" {
  let rt = @tide.Runtime::start(@sudoku.app, effects=@sudoku.effects)
  rt.tap("cell-10")
  rt.tap("notes")
  rt.tap("digit-8")
  rt.tap("notes")
  let before = rt.model()
  rt.take_calls() |> ignore
  rt.tap("digit-8")
  assert_eq(rt.read("record"), "8 doesn't fit the solution")
  assert_eq(rt.tone_of("cell-10"), "danger")
  assert_eq(rt.model().cells, before.cells)
  assert_eq(rt.model().notes, before.notes)
  assert_eq(rt.model().history, before.history)
  assert_eq(rt.take_calls().length(), 0)
  rt.tap("cell-0")
  rt.tap("digit-9")
  assert_eq(rt.read("record"), "Row 1 already has a 9")
  assert_eq(rt.read("status"), "41 to go")
  rt.signal("clock.every", Json::null())
  rt.signal("clock.every", Json::null())
  assert_eq(rt.read("cell-0"), "")
  rt.tap("digit-7")
  assert_eq(rt.read("record"), "✓ Correct!")
  assert_eq(rt.tone_of("cell-0"), "success")
  rt.tap("digit-9")
  assert_eq(rt.model().cells[0], 7)
  rt.tap("undo")
  assert_eq(rt.model().cells, before.cells)
  assert_eq(rt.model().notes, before.notes)
}

///|
test "S-08 restore keeps correct progress and removes only wrong answers from 1.0.0" {
  let old = @sudoku.new_game(1)
  let cells = old.cells.copy()
  cells[0] = 9
  cells[2] = 5
  cells[10] = 8
  cells[11] = 7
  cells[19] = 6
  let fixed = @sudoku.restore(@sudoku.save({ ..old, cells, seconds: 149, })).unwrap()
  assert_eq(fixed.seconds, 149)
  let expected = old.cells.copy()
  expected[2] = 5
  assert_eq(fixed.cells, expected)
  assert_eq(fixed.feedback, None)
}

///|
test "S-08 every candidate on every open square agrees with the solver across levels" {
  for level in [@sudoku.Easy, Medium, Hard] {
    let game = @sudoku.new_game(2, difficulty=level)
    let solved = @sudoku.solve(game.puzzle).unwrap()
    assert_eq(game.solution, solved)
    for index in 0..<81 {
      if game.cells[index] == 0 {
        let selected = @sudoku.update(game, CellTapped(index))
        for digit in 1..<10 {
          let next = @sudoku.update(selected, DigitTapped(digit))
          assert_eq(
            next.cells[index],
            if digit == solved[index] {
              digit
            } else {
              0
            },
          )
        }
      }
    }
  }
}

///|
test "S-05 privacy is available offline and pauses play without losing a move" {
  let rt = @tide.Runtime::start(@sudoku.app, effects=@sudoku.effects)
  rt.tap("cell-0")
  rt.tap("digit-7")
  rt.signal("clock.every", Json::null())
  rt.signal("clock.every", Json::null())
  assert_eq(rt.model().cells[0], 7)
  let before = rt.model()
  rt.tap("privacy")
  assert_eq(rt.read("privacy-title"), "Privacy policy")
  assert_eq(rt.listening(), ["app.state"])
  rt.tap("privacy-back")
  assert_eq(rt.model(), before)
  assert_eq(rt.listening(), ["app.state", "clock.every"])
}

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
  assert_eq(rt.prop_of("cell-\{empty}", "shade"), "fill")
  assert_eq(rt.tone_of("cell-\{empty}"), "plain")
  rt.tap("digit-\{clash}")
  assert_eq(rt.tone_of("cell-\{empty}"), "danger")
  rt.tap("erase")
  assert_eq(rt.read("cell-\{empty}"), "")
  assert_eq(rt.tone_of("cell-\{empty}"), "plain")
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
  assert_eq(rt.read("notes"), "Notes off")
  rt.tap("notes")
  assert_eq(rt.read("notes"), "Notes on")
  rt.tap("digit-3")
  rt.tap("digit-7")
  // Notes sit where the digit would on a keypad: three lines of three.
  assert_eq(rt.read("cell-\{index}"), "    3\n     \n7    ")
  assert_eq(rt.tone_of("cell-\{index}"), "muted")
  assert_eq(rt.model().cells[index], 0)
  rt.tap("digit-3")
  assert_eq(rt.read("cell-\{index}"), "     \n     \n7    ")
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
  rt.tap("notes")
  rt.tap("cell-\{neighbour}")
  rt.tap("digit-\{digit}")
  assert_true(rt.read("cell-\{neighbour}").contains(digit.to_string()))
  rt.tap("notes")
  rt.tap("cell-\{index}")
  rt.tap("digit-\{digit}")
  assert_eq(rt.read("cell-\{neighbour}"), "")
}

///|
test "I-09: a filled square can be erased by name, a given cannot" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let (index, digit) = open_move(rt.model())
  // An empty square offers nothing to erase.
  assert_eq(rt.prop_of("cell-\{index}", "actions"), "")
  rt.tap("cell-\{index}")
  rt.tap("digit-\{digit}")
  assert_eq(rt.prop_of("cell-\{index}", "actions"), "Erase")
  // Select somewhere else: the action names its own square.
  let given = rt.model().puzzle.search_by(fn(d) { d != 0 }).unwrap()
  rt.tap("cell-\{given}")
  assert_eq(rt.prop_of("cell-\{given}", "actions"), "")
  let refused = Ok(rt.act("cell-\{given}", "Erase")) catch { e => Err(e) }
  assert_true(refused is Err(NotListening(_, Act)))
  let unknown = Ok(rt.act("cell-\{index}", "Explode")) catch { e => Err(e) }
  assert_true(unknown is Err(WrongPayload(Act, _)))
  rt.act("cell-\{index}", "Erase")
  assert_eq(rt.read("cell-\{index}"), "")
  assert_eq(rt.prop_of("cell-\{index}", "actions"), "")
  rt.tap("undo")
  assert_eq(rt.read("cell-\{index}"), digit.to_string())
}

///|
test "undo steps back one move at a time" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let start = rt.model().cells
  let (index, digit) = open_move(rt.model())
  // I-09: with nothing to undo the button is disabled, and the core
  // refuses a tap on it whatever a renderer sends.
  assert_eq(rt.prop_of("undo", "disabled"), "true")
  let refused = Ok(rt.tap("undo")) catch { e => Err(e) }
  assert_true(refused is Err(NotListening(_, Tap)))
  assert_eq(rt.model().cells, start)
  rt.tap("cell-\{index}")
  rt.tap("digit-\{digit}")
  assert_eq(rt.prop_of("undo", "disabled"), "")
  rt.tap("erase")
  rt.tap("undo")
  assert_eq(rt.read("cell-\{index}"), digit.to_string())
  rt.tap("undo")
  assert_eq(rt.model().cells, start)
  assert_eq(rt.prop_of("undo", "disabled"), "true")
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

///|
test "a saved game restores, tampered saves are refused" {
  let rt = @tide.Runtime::start(@sudoku.app)
  rt.tap("level-Hard")
  rt.tap("cell-0")
  rt.tap("digit-2")
  assert_eq(rt.model().cells[0], 2)
  let played = rt.model()
  let restored = @sudoku.restore(@sudoku.save(played)).unwrap()
  assert_eq(restored.cells, played.cells)
  assert_eq(restored.puzzle, played.puzzle)
  assert_eq(restored.difficulty, Hard)
  assert_true(@sudoku.restore("not json") is None)
  assert_true(@sudoku.restore("{\"seed\":1}") is None)
  // Changing a given cell is not a legal continuation of the puzzle.
  let given = played.puzzle.search_by(fn(cell) { cell != 0 }).unwrap()
  let forged = played.cells.copy()
  forged[given] = forged[given] % 9 + 1
  assert_true(
    @sudoku.restore(@sudoku.save({ ..played, cells: forged, })) is None,
  )
}

///|
test "the game loads from storage at launch and saves after each move" {
  let rt = @tide.Runtime::start(@sudoku.app, effects=@sudoku.effects)
  let first = rt.take_calls()
  assert_eq(first.map(fn(call) { call.name }), ["storage.get", "storage.get"])
  assert_eq(first[0].args.stringify(), "{\"key\":\"game\"}")
  assert_eq(first[1].args.stringify(), "{\"key\":\"records\"}")
  let earlier = @tide.Runtime::start(@sudoku.app)
  earlier.tap("level-Medium")
  rt.answer("storage.get", Ok(ToJson::to_json(@sudoku.save(earlier.model()))))
  assert_eq(rt.model().difficulty, Medium)
  assert_eq(rt.tone_of("level-Medium"), "accent")
  // Selecting a cell changes nothing worth saving. Placing a digit does.
  let empty = rt.model().cells.search(0).unwrap()
  rt.tap("cell-\{empty}")
  assert_eq(rt.take_calls().length(), 0)
  rt.tap("digit-\{rt.model().solution[empty]}")
  let calls = rt.take_calls()
  assert_eq(calls.map(fn(call) { call.name }), ["storage.set"])
  assert_true(calls[0].wants_reply == false)
}

///|
test "an answer is delivered once, over the JSON bridge" {
  let rt = @tide.Runtime::start(@sudoku.app, effects=@sudoku.effects)
  assert_true(
    rt.first_frame().contains("\"calls\":[{\"id\":0,\"name\":\"storage.get\""),
  )
  inspect(
    rt.handle("{\"result\":0,\"ok\":null}"),
    content=(
      #|{"version":0,"patches":[]}
    ),
  )
  inspect(
    rt.handle("{\"result\":0,\"ok\":null}"),
    content=(
      #|{"version":0,"error":"no such call"}
    ),
  )
}

///|
test "the board is nine boxes of nine cells, in reading order" {
  let rt = @tide.Runtime::start(@sudoku.app)
  let board = rt.element().children[4]
  assert_eq(board.key, Some("board"))
  assert_eq(board.children.length(), 9)
  // The middle box starts at row 3, column 3, which is cell 30.
  let middle = board.children[4]
  assert_eq(middle.props.get("columns"), Some(Num(3)))
  assert_eq(middle.props.get("square"), Some(Flag(true)))
  assert_eq(middle.children.map(fn(cell) { cell.key.unwrap() }), [
    "cell-30", "cell-31", "cell-32", "cell-39", "cell-40", "cell-41", "cell-48",
    "cell-49", "cell-50",
  ])
}

///|
test "selecting a cell fills it, tints its row, column and box, and marks equal digits" {
  let rt = @tide.Runtime::start(@sudoku.app)
  // Seed 1 on Easy has a 2 at cell 1 and another at cell 14.
  assert_eq(rt.read("cell-1"), "2")
  assert_eq(rt.read("cell-14"), "2")
  assert_eq(rt.prop_of("cell-14", "shade"), "")
  rt.tap("cell-1")
  assert_eq(rt.tone_of("cell-1"), "strong") // a given keeps its own tone
  assert_eq(rt.prop_of("cell-1", "shade"), "fill")
  assert_eq(rt.prop_of("cell-0", "shade"), "tint") // same row
  assert_eq(rt.prop_of("cell-73", "shade"), "tint") // same column
  assert_eq(rt.prop_of("cell-20", "shade"), "tint") // same box
  assert_eq(rt.prop_of("cell-14", "shade"), "mid") // same digit
  assert_eq(rt.prop_of("cell-80", "shade"), "") // unrelated
  rt.tap("cell-80")
  assert_eq(rt.prop_of("cell-0", "shade"), "")
}

///|
test "the clock ticks while the app is in front and stops in the background" {
  let rt = @tide.Runtime::start(@sudoku.app, effects=@sudoku.effects)
  assert_eq(rt.listening(), ["app.state", "clock.every"])
  let (opened, closed) = rt.take_listens()
  assert_eq(opened.map(fn(stream) { stream.name }), ["app.state", "clock.every"])
  assert_eq(closed, [])
  assert_eq(rt.read("clock"), "0:00")
  rt.signal("clock.every", Json::null())
  rt.signal("clock.every", Json::null())
  assert_eq(rt.read("clock"), "0:02")
  // Going to the background closes the clock stream. Nothing else has to.
  rt.signal("app.state", "background")
  assert_eq(rt.listening(), ["app.state"])
  assert_eq(rt.take_listens().1.length(), 1)
  // Leaving the front saves the game, with the time played.
  let saved = rt.take_calls().filter(fn(call) { call.name == "storage.set" })
  assert_eq(saved.length(), 1)
  assert_true(saved[0].args.stringify().contains("\\\"seconds\\\":2"))
  rt.signal("app.state", "active")
  assert_eq(rt.listening(), ["app.state", "clock.every"])
  assert_eq(rt.read("clock"), "0:02")
}

///|
test "a stream event crosses the JSON bridge, and a late one is dropped" {
  let rt = @tide.Runtime::start(@sudoku.app, effects=@sudoku.effects)
  let frame = rt.first_frame()
  assert_true(frame.contains("\"listen\":[{\"id\":2,\"name\":\"app.state\""))
  assert_true(
    frame.contains("{\"id\":3,\"name\":\"clock.every\",\"args\":{\"ms\":1000}"),
  )
  assert_true(rt.handle("{\"signal\":3,\"value\":null}").contains("0:01"))
  let reply = rt.handle("{\"signal\":2,\"value\":\"background\"}")
  assert_true(reply.contains("\"name\":\"storage.set\""))
  assert_true(reply.has_suffix("\"unlisten\":[3]}"))
  // The host had not heard yet and sends one more tick. Nothing happens.
  inspect(
    rt.handle("{\"signal\":3,\"value\":null}"),
    content=(
      #|{"version":2,"patches":[]}
    ),
  )
}

///|
test "time reads as minutes and seconds" {
  assert_eq(@sudoku.clock_text(0), "0:00")
  assert_eq(@sudoku.clock_text(67), "1:07")
  assert_eq(@sudoku.clock_text(3600), "60:00")
}

///|
test "the pad counts what is left of each digit and dims a finished one" {
  let rt = @tide.Runtime::start(@sudoku.app, effects=@sudoku.effects)
  // Seed 1 on Easy starts with six 2s on the board.
  assert_eq(rt.read("left-2"), "3")
  assert_eq(rt.tone_of("digit-2"), "plain")
  let (index, digit) = open_move(rt.model())
  let before = @sudoku.remaining(rt.model(), digit)
  rt.tap("cell-\{index}")
  rt.tap("digit-\{digit}")
  assert_eq(rt.read("left-\{digit}"), (before - 1).to_string())
  assert_eq(rt.tone_of("cell-\{index}"), "success")
  rt.signal("clock.every", Json::null())
  rt.signal("clock.every", Json::null())
  // A player's own digit is accent after the success flash.
  assert_eq(rt.tone_of("cell-\{index}"), "accent")
}

///|
test "a screen reader hears where a square is, what it holds and its state" {
  let rt = @tide.Runtime::start(@sudoku.app)
  // Seed 1 on Easy: the first square is empty and the second is a given 2.
  assert_eq(rt.prop_of("cell-0", "label"), "Row 1, column 1, empty")
  assert_eq(rt.prop_of("cell-1", "label"), "Row 1, column 2, 2, given")
  // Selected is a state the screen reader announces, not a word in the label.
  assert_eq(rt.prop_of("cell-0", "selected"), "")
  rt.tap("cell-0")
  assert_eq(rt.prop_of("cell-0", "label"), "Row 1, column 1, empty")
  assert_eq(rt.prop_of("cell-0", "selected"), "true")
  assert_eq(rt.prop_of("cell-1", "selected"), "")
  rt.tap("digit-2")
  assert_eq(rt.prop_of("cell-0", "label"), "Row 1, column 1, 2, clashes")
  assert_eq(rt.prop_of("cell-1", "label"), "Row 1, column 2, 2, given, clashes")
  rt.tap("erase")
  rt.tap("notes")
  rt.tap("digit-4")
  rt.tap("digit-8")
  assert_eq(rt.prop_of("cell-0", "label"), "Row 1, column 1, notes 4 8")
  assert_eq(rt.prop_of("digit-2", "label"), "2, 3 left")
  // I-09: the level in play is the selected one of three, and the title is a heading.
  assert_eq(rt.prop_of("level-Easy", "selected"), "true")
  assert_eq(rt.prop_of("level-Hard", "selected"), "")
  rt.tap("level-Hard")
  assert_eq(rt.prop_of("level-Easy", "selected"), "")
  assert_eq(rt.prop_of("level-Hard", "selected"), "true")
  assert_true(
    rt
    .element()
    .outline()
    .contains("Text \"Sudoku\" tone=\"strong\" heading=true"),
  )
}

///|
/// Fills every empty cell with its solution, through the screen.
fn play_out(rt : @tide.Runtime[@sudoku.Model, @sudoku.Msg]) -> Unit raise {
  let solution = @sudoku.solve(rt.model().puzzle).unwrap()
  for index in 0..<81 {
    if rt.model().cells[index] == 0 {
      rt.tap("cell-\{index}")
      rt.tap("digit-\{solution[index]}")
    }
  }
}

///|
/// S-03: games won and best times per level.
test "a win is counted once at its level, with the best time, and saved" {
  let rt = @tide.Runtime::start(@sudoku.app, effects=@sudoku.effects)
  assert_eq(rt.read("record"), "Easy: no wins yet")
  for _ in 0..<75 {
    rt.signal("clock.every", Json::null())
  }
  rt.take_calls() |> ignore
  play_out(rt)
  assert_eq(rt.read("status"), "Solved")
  assert_eq(rt.read("record"), "Easy: 1 won, best 1:15")
  rt.signal("clock.every", Json::null())
  rt.signal("clock.every", Json::null())
  assert_eq(rt.model().feedback, None)
  assert_eq(rt.listening(), ["app.state"])
  assert_eq(rt.read("clock"), "1:15")
  let saved = rt
    .take_calls()
    .filter(fn(call) { call.args.stringify().contains("\"key\":\"records\"") })
  assert_true(saved.length() >= 1)
  assert_eq(
    @sudoku.read_records(
      match saved[saved.length() - 1].args {
        { "value": String(text), .. } => text
        _ => ""
      },
    ),
    Some(rt.model().records),
  )
  // Taking a digit out and putting it back is the same win, not a second one.
  let last = rt.model().selected.unwrap()
  let digit = rt.model().cells[last]
  rt.tap("erase")
  assert_eq(rt.read("status"), "1 to go")
  rt.tap("digit-\{digit}")
  assert_eq(rt.read("record"), "Easy: 1 won, best 1:15")
  // The record outlives the game and belongs to its level.
  rt.tap("new-game")
  assert_eq(rt.read("record"), "Easy: 1 won, best 1:15")
  // A slower win adds to the count and leaves the best time alone.
  for _ in 0..<80 {
    rt.signal("clock.every", Json::null())
  }
  play_out(rt)
  assert_eq(rt.read("record"), "Easy: 2 won, best 1:15")
  // A faster one replaces it.
  rt.tap("new-game")
  rt.signal("clock.every", Json::null())
  play_out(rt)
  assert_eq(rt.read("record"), "Easy: 3 won, best 0:01")
  rt.tap("level-Hard")
  assert_eq(rt.read("record"), "Hard: no wins yet")
}

///|
/// S-03: records come back at launch, and stored text is never trusted.
test "records load from storage at launch, bad ones are refused" {
  let rt = @tide.Runtime::start(@sudoku.app, effects=@sudoku.effects)
  let records : Array[@sudoku.Record] = [
    { won: 4, best: Some(187), },
    { won: 0, best: None, },
    { won: 1, best: Some(754), },
  ]
  assert_eq(@sudoku.read_records(@sudoku.save_records(records)), Some(records))
  // The game is asked for first, then the records.
  rt.answer("storage.get", Ok(Json::null()))
  rt.answer("storage.get", Ok(ToJson::to_json(@sudoku.save_records(records))))
  assert_eq(rt.read("record"), "Easy: 4 won, best 3:07")
  rt.tap("level-Medium")
  assert_eq(rt.read("record"), "Medium: no wins yet")
  rt.tap("level-Hard")
  assert_eq(rt.read("record"), "Hard: 1 won, best 12:34")
  assert_true(@sudoku.read_records("not json") is None)
  assert_true(@sudoku.read_records("[]") is None)
  let negative = "[{\"won\":-1,\"best\":null},{\"won\":0,\"best\":null},{\"won\":0,\"best\":null}]"
  assert_true(@sudoku.read_records(negative) is None)
  // A best time with nothing won, and a win with no time, are both forged.
  let timed = "[{\"won\":0,\"best\":9},{\"won\":0,\"best\":null},{\"won\":0,\"best\":null}]"
  assert_true(@sudoku.read_records(timed) is None)
  let untimed = "[{\"won\":2,\"best\":null},{\"won\":0,\"best\":null},{\"won\":0,\"best\":null}]"
  assert_true(@sudoku.read_records(untimed) is None)
}

///|
/// S-03: a solved game that was saved and comes back is not won again.
test "a restored solved game is not counted a second time" {
  let earlier = @tide.Runtime::start(@sudoku.app)
  play_out(earlier)
  assert_eq(earlier.read("record"), "Easy: 1 won, best 0:00")
  let rt = @tide.Runtime::start(@sudoku.app, effects=@sudoku.effects)
  rt.answer("storage.get", Ok(ToJson::to_json(@sudoku.save(earlier.model()))))
  rt.answer(
    "storage.get",
    Ok(ToJson::to_json(@sudoku.save_records(earlier.model().records))),
  )
  assert_eq(rt.read("status"), "Solved")
  assert_eq(rt.read("record"), "Easy: 1 won, best 0:00")
  let last = earlier.model().selected.unwrap()
  let digit = rt.model().cells[last]
  rt.tap("cell-\{last}")
  rt.tap("erase")
  rt.tap("digit-\{digit}")
  assert_eq(rt.read("status"), "Solved")
  assert_eq(rt.read("record"), "Easy: 1 won, best 0:00")
}
