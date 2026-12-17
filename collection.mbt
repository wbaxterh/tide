///|
/// Ordered records for a small model. Use immutable values and a pure,
/// stable string key. Snapshots copy the array, not the records inside it.
pub struct Collection[T] {
  ready : Bool
  error : String?
  priv key : (T) -> String
  priv valid : (T) -> Bool
  priv rows : Array[T]
  priv positions : Map[String, Int32]
}

///|
/// Start empty. Set waiting for persisted data to block edits until restore.
/// Optional validation runs on both incoming records and edits.
///
/// ```mbt check
/// test {
///   let c = @tide.Collection::new(fn(s : String) { s }, waiting=true)
///   assert_false(c.ready)
///   assert_true(c.save("x", None) is None)
/// }
/// ```
pub fn[T] Collection::new(
  key : (T) -> String,
  waiting~ : Bool = false,
  valid~ : (T) -> Bool = fn(_) { true },
) -> Collection[T] {
  { key, valid, ready: !waiting, error: None, rows: [], positions: Map([]), }
}

///|
fn[T] Collection::indexed(
  self : Collection[T],
  rows : Array[T],
) -> Collection[T] {
  let positions : Map[String, Int32] = Map([])
  for i, item in rows {
    let id = (self.key)(item)
    positions[id] = i
  }
  { ..self, rows, positions, ready: true, }
}

///|
/// Accept one storage result. Missing data starts empty. A read failure,
/// invalid record, blank key or duplicate locks the collection for this run.
///
/// ```mbt check
/// test {
///   let c = @tide.Collection::new(fn(s : String) { s }, waiting=true)
///   assert_true(c.restore(Ok(None)).ready)
///   assert_false(c.restore(Ok(Some(["x", "x"]))).ready)
/// }
/// ```
pub fn[T] Collection::restore(
  self : Collection[T],
  result : Result[Array[T]?, String],
) -> Collection[T] {
  if self.ready || self.error is Some(_) {
    return self
  }
  match result {
    Err(reason) => { ..self, error: Some(reason), }
    Ok(None) => { ..self, ready: true, }
    Ok(Some(items)) => {
      for item in items {
        if !(self.valid)(item) || (self.key)(item).trim().is_empty() {
          return { ..self, error: Some("Invalid record"), }
        }
      }
      let restored = self.indexed(items.copy())
      if restored.positions.length() != items.length() {
        return { ..self, error: Some("Duplicate key"), }
      }
      restored
    }
  }
}

///|
/// Append with None or replace in place with Some(original key). Return
/// None for an unknown original, collision, invalid value or blocked edit.
///
/// ```mbt check
/// test {
///   let c = @tide.Collection::new(fn(s : String) { s })
///   let saved = c.save("a", None).unwrap()
///   assert_true(saved.save("a", None) is None)
///   assert_eq(saved.save("b", Some("a")).unwrap().items(), ["b"])
/// }
/// ```
pub fn[T] Collection::save(
  self : Collection[T],
  value : T,
  original : String?,
) -> Collection[T]? {
  if !self.ready || !(self.valid)(value) {
    return None
  }
  let id = (self.key)(value)
  if id.trim().is_empty() ||
    (original != Some(id) && self.positions.contains(id)) {
    return None
  }
  match original {
    None => Some(self.indexed([..self.rows, value]))
    Some(old) => {
      guard self.positions.get(old) is Some(i) else { return None }
      let rows = self.rows.copy()
      rows[i] = value
      Some(self.indexed(rows))
    }
  }
}

///|
/// Look up a record by its exact key.
///
/// ```mbt check
/// test {
///   let c = @tide.Collection::new(fn(n : Int32) { n.to_string() })
///   assert_eq(c.save(3, None).unwrap().get("3"), Some(3))
/// }
/// ```
pub fn[T] Collection::get(self : Collection[T], id : String) -> T? {
  self.positions.get(id).map(fn(i) { self.rows[i] })
}

///|
/// Remove one key, retaining the order of the other records. Missing keys
/// leave the collection alone.
///
/// ```mbt check
/// test {
///   let c = @tide.Collection::new(fn(s : String) { s }).save("a", None).unwrap()
///   assert_true(c.remove("a").items().is_empty())
///   assert_eq(c.items(), ["a"])
/// }
/// ```
pub fn[T] Collection::remove(
  self : Collection[T],
  id : String,
) -> Collection[T] {
  guard self.positions.get(id) is Some(i) else { return self }
  let rows = self.rows.copy()
  ignore(rows.remove(i))
  self.indexed(rows)
}

///|
/// Copy all rows in insertion order.
///
/// ```mbt check
/// test {
///   let c = @tide.Collection::new(fn(s : String) { s })
///   c.items().push("outside")
///   assert_true(c.items().is_empty())
/// }
/// ```
pub fn[T] Collection::items(self : Collection[T]) -> Array[T] {
  self.rows.copy()
}

///|
/// Select rows without changing what gets persisted.
///
/// ```mbt check
/// test {
///   let c = @tide.Collection::new(fn(s : String) { s }, waiting=true)
///   let rows = c.restore(Ok(Some(["one", "two", "three"])))
///   assert_eq(rows.filter(fn(s) { s.length() == 3 }), ["one", "two"])
/// }
/// ```
pub fn[T] Collection::filter(
  self : Collection[T],
  keep : (T) -> Bool,
) -> Array[T] {
  self.rows.filter(keep)
}

///|
/// Return a copy for the save callback of `persist`. Pending and failed
/// reads yield None, so an empty fallback cannot overwrite stored data.
///
/// ```mbt check
/// test {
///   let c = @tide.Collection::new(fn(s : String) { s }, waiting=true)
///   assert_eq(c.restore(Err("offline")).snapshot(), None)
///   assert_eq(c.restore(Ok(None)).snapshot(), Some([]))
/// }
/// ```
pub fn[T] Collection::snapshot(self : Collection[T]) -> Array[T]? {
  if self.ready {
    Some(self.items())
  } else {
    None
  }
}
