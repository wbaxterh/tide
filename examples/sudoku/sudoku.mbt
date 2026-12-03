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
}

///|
pub(all) enum Msg {
  CellTapped(Int32)
  DigitTapped(Int32)
  EraseTapped
  UndoTapped
  NotesSwitched(Bool)
  DifficultyTapped(Difficulty)
  NewGameTapped
  /// A saved game came back from the phone's storage.
  Restored(String)
  /// One second of play passed.
  Ticked
  /// The app came to the front or went to the background.
  AppMoved(in_front~ : Bool)
}

///|
pub fn new_game(seed : Int32, difficulty~ : Difficulty = Easy) -> Model {
  let puzzle = generate(seed, clues=difficulty.clues())
  {
    seed,
    difficulty,
    puzzle,
    cells: puzzle.copy(),
    notes: Array::make(81, 0),
    selected: None,
    noting: false,
    history: [],
    seconds: 0,
    in_front: true,
  }
}

///|
pub fn update(model : Model, msg : Msg) -> Model {
  match msg {
    CellTapped(index) => { ..model, selected: Some(index), }
    DigitTapped(digit) => write(model, digit)
    EraseTapped => write(model, 0)
    UndoTapped => undo(model)
    NotesSwitched(noting) => { ..model, noting, }
    DifficultyTapped(difficulty) => new_game(model.seed + 1, difficulty~)
    NewGameTapped => new_game(model.seed + 1, difficulty=model.difficulty)
    Ticked => { ..model, seconds: model.seconds + 1, }
    AppMoved(in_front~) => { ..model, in_front, }
    Restored(text) =>
      match restore(text) {
        Some(saved) => saved
        None => model
      }
  }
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
  { ..model, cells, notes, history: [..model.history, before], }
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
    if (mask & (1 << digit)) != 0 {
      out.write_string(digit.to_string())
    }
  }
  out.to_string()
}

///|
fn cell(model : Model, index : Int32) -> @tide.Node[Msg] {
  let digit = model.cells[index]
  let pencilled = digit == 0 && model.notes[index] != 0
  let label = if digit != 0 {
    digit.to_string()
  } else {
    notes_text(model.notes[index])
  }
  let tone : @tide.Tone = if conflicts(model.cells, index) {
    Danger
  } else if model.selected == Some(index) {
    Accent
  } else if model.puzzle[index] != 0 {
    Strong
  } else if pencilled {
    Muted
  } else {
    Plain
  }
  @tide.button(
    label,
    on_tap=CellTapped(index),
    tone~,
    shade=shade(model, index),
    key="cell-\{index}",
  )
}

///|
/// Marks what relates to the selected cell: its row, column and box are
/// tinted, and every cell holding the same digit is filled.
fn shade(model : Model, index : Int32) -> @tide.Shade {
  guard model.selected is Some(selected) && selected != index else { Flat }
  let digit = model.cells[selected]
  if digit != 0 && model.cells[index] == digit {
    Fill
  } else if peers(selected).contains(index) {
    Tint
  } else {
    Flat
  }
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
    key="level-\{difficulty.name()}",
  )
}

///|
pub fn view(model : Model) -> @tide.Node[Msg] {
  let boxes = Array::makei(9, fn(b) {
    @tide.grid(
      Array::makei(9, fn(i) {
        cell(model, (b / 3 * 3 + i / 3) * 9 + b % 3 * 3 + i % 3)
      }),
      columns=3,
      spacing=2,
      square=true,
    )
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
    @tide.row(spacing=8, [
      level(model, Easy),
      level(model, Medium),
      level(model, Hard),
    ]),
    @tide.row([
      @tide.text(status(model), key="status"),
      @tide.text(clock_text(model.seconds), tone=Muted, key="clock"),
    ]),
    @tide.grid(boxes, columns=3, spacing=8, key="board"),
    @tide.row(pad, key="pad"),
    @tide.row(spacing=8, [
      @tide.toggle(
        "Notes",
        on=model.noting,
        on_switch=fn(on) { NotesSwitched(on) },
        key="notes",
      ),
      @tide.button("Undo", on_tap=UndoTapped, key="undo"),
      @tide.button("Erase", on_tap=EraseTapped, key="erase"),
      @tide.button("New game", on_tap=NewGameTapped, key="new-game"),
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
  }
  let seconds = match fields.get("seconds") {
    Some(Number(n, ..)) if n >= 0 => n.to_int()
    _ => 0
  }
  Some({ ..fresh, cells, notes, seconds, })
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
/// Loads the saved game at launch and saves after every change to the
/// board, every ten seconds of play, and when the app leaves the front.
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
  ],
  after: fn(model, msg) {
    match msg {
      Restored(_)
      | CellTapped(_)
      | NotesSwitched(_)
      | AppMoved(in_front=true) => []
      Ticked if model.seconds % 10 != 0 => []
      _ =>
        [
          @tide.tell("storage.set", {
            "key": "game",
            "value": ToJson::to_json(save(model)),
          }),
        ]
    }
  },
  listen: fn(model) {
    let subs = [
      @tide.listen("app.state", {}, on_event=fn(state) {
        Some(AppMoved(in_front=state is String("active")))
      }),
    ]
    if model.in_front && !is_solved(model) {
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
