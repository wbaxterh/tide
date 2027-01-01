///|
#derive(Eq, Debug)
pub(all) enum Difficulty {
  Easy
  Medium
  Hard
}

///|
/// How many cells a puzzle starts with.
pub fn Difficulty::clues(self : Difficulty) -> Int32 {
  match self {
    Easy => 40
    Medium => 34
    Hard => 28
  }
}

///|
fn Difficulty::name(self : Difficulty) -> String {
  match self {
    Easy => "Easy"
    Medium => "Medium"
    Hard => "Hard"
  }
}

///|
/// Where this level sits in `Model::records`.
fn Difficulty::index(self : Difficulty) -> Int32 {
  match self {
    Easy => 0
    Medium => 1
    Hard => 2
  }
}

///|
/// Games won at one level, and the fastest of them in seconds.
#derive(Eq, Debug)
pub(all) struct Record {
  won : Int32
  best : Int32?
}

///|
/// One empty record per level: Easy, Medium, Hard.
pub fn no_records() -> Array[Record] {
  Array::make(3, { won: 0, best: None, })
}

///|
/// The board as it was before a move, for undo.
#derive(Eq, Debug)
pub(all) struct Snapshot {
  cells : Array[Int32]
  notes : Array[Int32]
}

///|
#derive(Eq, Debug)
pub(all) struct Model {
  seed : Int32
  difficulty : Difficulty
  puzzle : Array[Int32]
  solution : Array[Int32]
  /// Only for display. A rejected digit never enters cells or history.
  feedback : Feedback?
  cells : Array[Int32]
  /// One bitmask per cell: bit `d` set means digit `d` is pencilled in.
  notes : Array[Int32]
  selected : Int32?
  noting : Bool
  history : Array[Snapshot]
  /// Time played, in seconds.
  seconds : Int32
  /// False while the app is in the background, so the clock stops.
  in_front : Bool
  /// Wins and best times, one per level. They outlive the game.
  records : Array[Record]
  /// True once this game's win is in `records`, so it counts once.
  counted : Bool
  showing_privacy : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct Feedback {
  index : Int32
  digit : Int32
  correct : Bool
  ticks : Int32
}

///|
#derive(Debug)
pub(all) enum Msg {
  CellTapped(Int32)
  DigitTapped(Int32)
  EraseTapped
  /// A square was erased by name, from a screen reader's actions.
  CellErased(Int32)
  UndoTapped
  NotesSwitched(Bool)
  DifficultyTapped(Difficulty)
  NewGameTapped
  PrivacyChanged(Bool)
  /// A saved game came back from the phone's storage.
  Restored(String)
  /// The saved records came back from the phone's storage.
  RecordsRestored(String)
  /// One second of play passed.
  Ticked
  /// The app came to the front or went to the background.
  AppMoved(in_front~ : Bool)
}

///|
pub fn new_game(
  seed : Int32,
  difficulty~ : Difficulty = Easy,
  records~ : Array[Record] = no_records(),
) -> Model {
  let (puzzle, solution) = deal(seed, difficulty.clues())
  {
    seed,
    difficulty,
    puzzle,
    solution,
    feedback: None,
    cells: puzzle.copy(),
    notes: Array::make(81, 0),
    selected: None,
    noting: false,
    history: [],
    seconds: 0,
    in_front: true,
    records,
    counted: false,
    showing_privacy: false,
  }
}

///|
pub fn update(model : Model, msg : Msg) -> Model {
  count_win(step(model, msg))
}

///|
/// Adds a game that has just been solved to its level's record. Erasing a
/// digit and putting it back does not win the same game twice.
fn count_win(model : Model) -> Model {
  if model.counted || !is_solved(model) {
    return model
  }
  let at = model.difficulty.index()
  let records = model.records.copy()
  let best = match records[at].best {
    Some(best) if best <= model.seconds => best
    _ => model.seconds
  }
  records[at] = { won: records[at].won + 1, best: Some(best), }
  { ..model, records, counted: true, }
}

///|
fn step(model : Model, msg : Msg) -> Model {
  if model.feedback is Some(f) && !f.correct && msg is EraseTapped {
    return { ..model, feedback: None, }
  }
  let model = match msg {
    Ticked | Restored(_) | RecordsRestored(_) => model
    _ => { ..model, feedback: None, }
  }
  match msg {
    PrivacyChanged(showing_privacy) => { ..model, showing_privacy, }
    CellTapped(index) => { ..model, selected: Some(index), }
    DigitTapped(digit) => write(model, digit)
    EraseTapped => write(model, 0)
    CellErased(index) => write({ ..model, selected: Some(index), }, 0)
    UndoTapped => undo(model)
    NotesSwitched(noting) => { ..model, noting, }
    DifficultyTapped(difficulty) => next_game(model, difficulty)
    NewGameTapped => next_game(model, model.difficulty)
    Ticked => {
      let feedback = match model.feedback {
        Some(f) if f.ticks > 1 => Some({ ..f, ticks: f.ticks - 1, })
        _ => None
      }
      let seconds = if is_solved(model) {
        model.seconds
      } else {
        model.seconds + 1
      }
      { ..model, seconds, feedback, }
    }
    AppMoved(in_front~) => { ..model, in_front, }
    Restored(text) =>
      match restore(text) {
        // A game saved after it was won has been counted already.
        Some(saved) =>
          { ..saved, records: model.records, counted: is_solved(saved), }
        None => model
      }
    RecordsRestored(text) =>
      match read_records(text) {
        Some(records) => { ..model, records, }
        None => model
      }
  }
}

///|
/// The same solution with different clues still counts as a repeat.
fn next_game(model : Model, difficulty : Difficulty) -> Model {
  for seed = model.seed; seed < 2147483647; {
    let next = new_game(seed + 1, difficulty~, records=model.records)
    if !appeared_before(next.solution, next.seed) {
      return next
    }
    continue seed + 1
  }
  model
}

///|
/// Every other cell that shares a row, column or box with `index`.
fn peers(index : Int32) -> Array[Int32] {
  let row = index / 9
  let col = index % 9
  let out = []
  for other in 0..<81 {
    let r = other / 9
    let c = other % 9
    let same_box = r / 3 == row / 3 && c / 3 == col / 3
    if other != index && (r == row || c == col || same_box) {
      out.push(other)
    }
  }
  out
}

///|
/// Applies a digit (or 0 to erase) to the selected cell. Cells the puzzle
/// came with never change. In notes mode a digit is pencilled in or out.
fn write(model : Model, digit : Int32) -> Model {
  let index = match model.selected {
    Some(index) if model.puzzle[index] == 0 => index
    _ => return model
  }
  if !model.noting &&
    @rules.checked_digit(model.cells[index], digit, model.solution[index]) !=
    digit {
    return {
      ..model,
      feedback: Some({ index, digit, correct: false, ticks: 2, }),
    }
  }
  let cells = model.cells.copy()
  let notes = model.notes.copy()
  if model.noting && digit != 0 {
    if cells[index] != 0 {
      return model
    }
    notes[index] = notes[index] ^ (1 << digit)
  } else {
    cells[index] = digit
    notes[index] = 0
    if digit != 0 {
      for peer in peers(index) {
        notes[peer] = notes[peer] & (1 << digit).lnot()
      }
    }
  }
  if cells == model.cells && notes == model.notes {
    return model
  }
  let before = Snapshot::{ cells: model.cells, notes: model.notes, }
  let feedback = if !model.noting && digit != 0 {
    Some(Feedback::{ index, digit, correct: true, ticks: 2, })
  } else {
    None
  }
  { ..model, cells, notes, feedback, history: [..model.history, before], }
}

///|
fn undo(model : Model) -> Model {
  let count = model.history.length()
  if count == 0 {
    return model
  }
  let last = model.history[count - 1]
  {
    ..model,
    cells: last.cells,
    notes: last.notes,
    history: Array::makei(count - 1, fn(i) { model.history[i] }),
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
/// The record at the level being played, like `Easy: 3 won, best 4:07`.
fn record_text(model : Model) -> String {
  let record = model.records[model.difficulty.index()]
  let level = model.difficulty.name()
  match record.best {
    Some(best) => "\{level}: \{record.won} won, best \{clock_text(best)}"
    None => "\{level}: no wins yet"
  }
}

///|
/// Minutes and seconds, like `4:07`.
pub fn clock_text(seconds : Int32) -> String {
  let rest = seconds % 60
  let pad = if rest < 10 { "0" } else { "" }
  "\{seconds / 60}:\{pad}\{rest}"
}

///|
fn notes_text(mask : Int32) -> String {
  let out = StringBuilder()
  for digit in 1..<10 {
    out.write_string(
      if (mask & (1 << digit)) != 0 {
        digit.to_string()
      } else {
        " "
      },
    )
    if digit % 3 != 0 {
      out.write_string(" ")
    } else if digit != 9 {
      out.write_string("\n")
    }
  }
  out.to_string()
}

///|
/// One square of the board. Tone says what the digit is: a given is
/// strong, the player's own digit is accent, a clash is danger, notes are
/// muted. Shade says how it relates to the selection.
fn cell(model : Model, index : Int32) -> @tide.Node[Msg] {
  let digit = model.cells[index]
  let pencilled = digit == 0 && model.notes[index] != 0
  let label = if digit != 0 {
    digit.to_string()
  } else if pencilled {
    notes_text(model.notes[index])
  } else {
    ""
  }
  let tone : @tide.Tone = if model.feedback is Some(f) && f.index == index {
    if f.correct {
      Success
    } else {
      Danger
    }
  } else if conflicts(model.cells, index) {
    Danger
  } else if model.puzzle[index] != 0 {
    Strong
  } else if pencilled {
    Muted
  } else if digit != 0 {
    Accent
  } else {
    Plain
  }
  @tide.button(
    label,
    on_tap=CellTapped(index),
    tone~,
    shade=if tone == Danger { Flat } else { shade(model, index) },
    selected=model.selected == Some(index),
    actions=if model.feedback is Some(f) && !f.correct && f.index == index {
      []
    } else if model.puzzle[index] == 0 && (digit != 0 || pencilled) {
      [("Erase", CellErased(index))]
    } else {
      []
    },
    spoken=spoken(model, index),
    key="cell-\{index}",
  )
}

///|
/// What a screen reader says for a square: where it is, what it holds,
/// and what the colors would have told a sighted player. That it is the
/// selected square is a state of the button, not part of these words.
fn spoken(model : Model, index : Int32) -> String {
  let out = StringBuilder()
  out.write_string("Row \{index / 9 + 1}, column \{index % 9 + 1}, ")
  let digit = model.cells[index]
  if digit != 0 {
    out.write_string(digit.to_string())
    if model.puzzle[index] != 0 {
      out.write_string(", given")
    }
    if conflicts(model.cells, index) {
      out.write_string(", clashes")
    } else if model.feedback is Some(f) && f.index == index && !f.correct {
      out.write_string(", incorrect")
    }
  } else if model.notes[index] != 0 {
    out.write_string("notes")
    for note in 1..<10 {
      if (model.notes[index] & (1 << note)) != 0 {
        out.write_string(" \{note}")
      }
    }
  } else {
    out.write_string("empty")
  }
  out.to_string()
}

///|
/// The selected cell is filled, every cell holding the same digit is
/// marked, and the rest of its row, column and box is tinted.
fn shade(model : Model, index : Int32) -> @tide.Shade {
  guard model.selected is Some(selected) else { Flat }
  if selected == index {
    return Fill
  }
  let digit = model.cells[selected]
  if digit != 0 && model.cells[index] == digit {
    Mid
  } else if peers(selected).contains(index) {
    Tint
  } else {
    Flat
  }
}

///|
/// How many of this digit are still to be placed.
pub fn remaining(model : Model, digit : Int32) -> Int32 {
  9 - model.cells.filter(fn(cell) { cell == digit }).length()
}

///|
fn level(model : Model, difficulty : Difficulty) -> @tide.Node[Msg] {
  let tone : @tide.Tone = if model.difficulty == difficulty {
    Accent
  } else {
    Plain
  }
  @tide.button(
    difficulty.name(),
    on_tap=DifficultyTapped(difficulty),
    tone~,
    selected=model.difficulty == difficulty,
    key="level-\{difficulty.name()}",
  )
}

///|
fn feedback_text(model : Model, f : Feedback) -> String {
  if f.correct {
    return "✓ Correct!"
  }
  for other in peers(f.index) {
    if model.cells[other] == f.digit {
      if other / 9 == f.index / 9 {
        return "Row \{other / 9 + 1} already has a \{f.digit}"
      }
      if other % 9 == f.index % 9 {
        return "Column \{other % 9 + 1} already has a \{f.digit}"
      }
      return "This box already has a \{f.digit}"
    }
  }
  "\{f.digit} doesn't fit the solution"
}

///|
pub fn view(model : Model) -> @tide.Node[Msg] {
  if model.showing_privacy {
    return @tide.column(spacing=16, [
      @tide.text(
        "Privacy policy",
        tone=Strong,
        heading=true,
        key="privacy-title",
      ),
      @tide.text("Sudoku by Huber Software"),
      @tide.text(
        "Play offline without an account. We do not collect, sell or share personal information. There are no ads, analytics or tracking.",
      ),
      @tide.text(
        "Your device saves the current puzzle, notes, time, wins and best times. A new game replaces the puzzle. Clear app data or delete the app to remove local saves. Device backups may be managed by your operating system.",
      ),
      @tide.text("Privacy questions: contact Wes Huber at weshuber.com."),
      @tide.button(
        "Back to game",
        on_tap=PrivacyChanged(false),
        key="privacy-back",
      ),
    ])
  }
  // Preview a rejected attempt just in the grid, never in the counters or save.
  let display = match model.feedback {
    Some(f) if !f.correct => {
      let cells = model.cells.copy()
      cells[f.index] = f.digit
      { ..model, cells, }
    }
    _ => model
  }
  let boxes = Array::makei(9, fn(b) {
    @tide.grid(
      Array::makei(9, fn(i) {
        cell(display, (b / 3 * 3 + i / 3) * 9 + b % 3 * 3 + i % 3)
      }),
      columns=3,
      spacing=1,
      square=true,
      ruled=true,
    )
  })
  let pad = Array::makei(9, fn(i) {
    let digit = i + 1
    @tide.button(
      digit.to_string(),
      on_tap=DigitTapped(digit),
      tone=if remaining(model, digit) <= 0 { Muted } else { Plain },
      spoken="\{digit}, \{remaining(model, digit)} left",
      key="digit-\{digit}",
    )
  })
  let left = Array::makei(9, fn(i) {
    let count = remaining(model, i + 1)
    @tide.text(
      if count > 0 {
        count.to_string()
      } else {
        ""
      },
      tone=Muted,
      align=Center,
      key="left-\{i + 1}",
    )
  })
  @tide.column(spacing=12, [
    @tide.row([
      @tide.text("Sudoku", tone=Strong, heading=true),
      @tide.button("Privacy", on_tap=PrivacyChanged(true), key="privacy"),
    ]),
    @tide.row(spacing=8, [
      level(model, Easy),
      level(model, Medium),
      level(model, Hard),
    ]),
    @tide.row([
      @tide.text(status(model), key="status"),
      @tide.text(clock_text(model.seconds), tone=Muted, align=End, key="clock"),
    ]),
    match model.feedback {
      Some(f) if !is_solved(model) =>
        @tide.text(
          feedback_text(model, f),
          tone=if f.correct { Success } else { Danger },
          key="record",
        )
      _ => @tide.text(record_text(model), tone=Muted, key="record")
    },
    @tide.grid(boxes, columns=3, spacing=2, ruled=true, key="board"),
    @tide.row(spacing=8, [
      @tide.button(
        "Undo",
        on_tap=UndoTapped,
        disabled=model.history.is_empty(),
        key="undo",
      ),
      @tide.button("Erase", on_tap=EraseTapped, key="erase"),
      @tide.button(
        if model.noting {
          "Notes on"
        } else {
          "Notes off"
        },
        on_tap=NotesSwitched(!model.noting),
        tone=if model.noting { Accent } else { Plain },
        key="notes",
      ),
      @tide.button(
        "New",
        on_tap=NewGameTapped,
        spoken="New game",
        key="new-game",
      ),
    ]),
    @tide.column(spacing=2, [
      @tide.grid(pad, columns=9, spacing=4, square=true, key="pad"),
      @tide.grid(left, columns=9, spacing=4),
    ]),
  ])
}

///|
pub let app : @tide.App[Model, Msg] = { init: new_game(1), update, view, }

///|
/// The game as text for the phone's storage. Undo history is not kept.
pub fn save(model : Model) -> String {
  let saved : Json = {
    "seed": ToJson::to_json(model.seed),
    "difficulty": ToJson::to_json(model.difficulty.name()),
    "cells": ToJson::to_json(model.cells),
    "notes": ToJson::to_json(model.notes),
    "seconds": ToJson::to_json(model.seconds),
  }
  saved.stringify()
}

///|
/// Reads a saved game. Anything that is not a legal continuation of the
/// puzzle its seed generates is refused, so stored text is never trusted.
pub fn restore(text : String) -> Model? {
  let json = @json.parse(text) catch { _ => return None }
  guard json is Object(fields) else { return None }
  guard fields.get("seed") is Some(Number(seed, ..)) else { return None }
  guard seed >= 1 && seed <= 2147483647 && seed.to_int().to_double() == seed else {
    return None
  }
  let difficulty = match fields.get("difficulty") {
    Some(String("Easy")) => Easy
    Some(String("Medium")) => Medium
    Some(String("Hard")) => Hard
    _ => return None
  }
  guard board_of(fields.get("cells"), 9) is Some(cells) else { return None }
  guard board_of(fields.get("notes"), 1022) is Some(notes) else { return None }
  let fresh = new_game(seed.to_int(), difficulty~)
  for index in 0..<81 {
    if fresh.puzzle[index] != 0 && cells[index] != fresh.puzzle[index] {
      return None
    }
    // Migrate older saves without throwing away valid progress or notes.
    cells[index] = @rules.checked_digit(0, cells[index], fresh.solution[index])
  }
  let seconds = match fields.get("seconds") {
    Some(Number(n, ..)) if n >= 0 => n.to_int()
    _ => 0
  }
  Some({ ..fresh, cells, notes, seconds, })
}

///|
/// The records as text for the phone's storage.
pub fn save_records(records : Array[Record]) -> String {
  let levels : Array[Json] = records.map(fn(record) {
    let best = match record.best {
      Some(best) => ToJson::to_json(best)
      None => Json::null()
    }
    { "won": ToJson::to_json(record.won), "best": best }
  })
  ToJson::to_json(levels).stringify()
}

///|
/// Reads saved records: three levels, each with a count that is not
/// negative and a best time only if something was won.
pub fn read_records(text : String) -> Array[Record]? {
  let json = @json.parse(text) catch { _ => return None }
  guard json is Array(levels) && levels.length() == 3 else { return None }
  let out = []
  for level in levels {
    guard level is Object(fields) else { return None }
    guard fields.get("won") is Some(Number(won, ..)) && won >= 0 else {
      return None
    }
    let best = match fields.get("best") {
      Some(Number(best, ..)) if best >= 0 && won > 0 => Some(best.to_int())
      Some(Null) | None if won == 0 => None
      _ => return None
    }
    out.push(Record::{ won: won.to_int(), best, })
  }
  Some(out)
}

///|
/// 81 whole numbers from 0 to `most`, or nothing.
fn board_of(json : Json?, most : Int32) -> Array[Int32]? {
  guard json is Some(Array(items)) && items.length() == 81 else { return None }
  let out = []
  for item in items {
    guard item is Number(n, ..) && n >= 0 && n <= most.to_double() else {
      return None
    }
    out.push(n.to_int())
  }
  Some(out)
}

///|
/// Loads the saved game and the records at launch. Saves the game after
/// every change to the board, every ten seconds of play, and when the app
/// leaves the front. Saves the records whenever the game on screen is won.
/// The clock ticks only while there is a game to play and the app is in
/// front: when either stops being true the stream is closed for us.
pub let effects : @tide.Effects[Model, Msg] = {
  at_start: [
    @tide.call("storage.get", { "key": "game" }, reply=fn(result) {
      match result {
        Ok(String(text)) => Some(Restored(text))
        _ => None
      }
    }),
    @tide.call("storage.get", { "key": "records" }, reply=fn(result) {
      match result {
        Ok(String(text)) => Some(RecordsRestored(text))
        _ => None
      }
    }),
  ],
  after: fn(model, msg) {
    match msg {
      Restored(_)
      | RecordsRestored(_)
      | PrivacyChanged(_)
      | CellTapped(_)
      | NotesSwitched(_)
      | AppMoved(in_front=true) => []
      DigitTapped(_) if model.feedback is Some(f) && !f.correct => []
      Ticked if is_solved(model) || model.seconds % 10 != 0 => []
      _ => {
        let calls = [
          @tide.tell("storage.set", {
            "key": "game",
            "value": ToJson::to_json(save(model)),
          }),
        ]
        if is_solved(model) {
          calls.push(
            @tide.tell("storage.set", {
              "key": "records",
              "value": ToJson::to_json(save_records(model.records)),
            }),
          )
        }
        calls
      }
    }
  },
  listen: fn(model) {
    let subs = [
      @tide.listen("app.state", {}, on_event=fn(state) {
        Some(AppMoved(in_front=state is String("active")))
      }),
    ]
    if model.in_front &&
      !model.showing_privacy &&
      (!is_solved(model) || model.feedback != None) {
      subs.push(
        @tide.listen("clock.every", { "ms": 1000 }, on_event=fn(_) {
          Some(Ticked)
        }),
      )
    }
    subs
  },
}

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
