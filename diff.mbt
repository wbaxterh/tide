///|
/// One instruction for a renderer. `path` is the list of child indexes
/// from the root to the node the instruction applies to.
#derive(Eq, Debug, ToJson)
pub(all) enum Patch {
  Replace(path~ : Array[Int32], element~ : Element)
  SetProp(path~ : Array[Int32], name~ : String, value~ : Prop)
  RemoveProp(path~ : Array[Int32], name~ : String)
  SetEvents(path~ : Array[Int32], events~ : Array[Event])
  Insert(path~ : Array[Int32], index~ : Int32, element~ : Element)
  Remove(path~ : Array[Int32], index~ : Int32)
  Reorder(path~ : Array[Int32], order~ : Array[Int32])
}

///|
/// The patches that turn `prev` into `next`. Unique sibling keys keep
/// their identity across moves. Unkeyed children match by relative order.
/// Duplicate keys in either sibling group fall back to positional matching.
/// A kind change always replaces the node.
///
/// ```mbt check
/// test {
///   let before : @tide.Node[Unit] = @tide.column([@tide.text("1 left")])
///   let after : @tide.Node[Unit] = @tide.column([
///     @tide.text("2 left"),
///     @tide.text("Milk"),
///   ])
///   debug_inspect(
///     @tide.diff(before.lower(), after.lower()),
///     content=(
///       #|[
///       #|  SetProp(path=[0], name="text", value=Str("2 left")),
///       #|  Insert(
///       #|    path=[],
///       #|    index=1,
///       #|    element={
///       #|      kind: Text,
///       #|      key: None,
///       #|      props: { "text": Str("Milk") },
///       #|      events: [],
///       #|      children: [],
///       #|    },
///       #|  ),
///       #|]
///     ),
///   )
/// }
/// ```
pub fn diff(prev : Element, next : Element) -> Array[Patch] {
  let out = []
  diff_into(prev, next, [], out)
  out
}

///|
fn diff_into(
  prev : Element,
  next : Element,
  path : Array[Int32],
  out : Array[Patch],
) -> Unit {
  if prev.kind != next.kind || prev.key != next.key {
    out.push(Replace(path=path.copy(), element=next))
    return
  }
  for name, value in next.props {
    match prev.props.get(name) {
      Some(old) if old == value => ()
      _ => out.push(SetProp(path=path.copy(), name~, value~))
    }
  }
  for name, _ in prev.props {
    if !next.props.contains(name) {
      out.push(RemoveProp(path=path.copy(), name~))
    }
  }
  if prev.events != next.events {
    out.push(SetEvents(path=path.copy(), events=next.events))
  }
  let before = prev.children.length()
  let after = next.children.length()
  let shared = if before < after { before } else { after }
  // Most frames have identical key order. Avoid allocating indexes for them.
  for i in 0..<shared {
    if prev.children[i].key != next.children[i].key {
      if diff_keyed(prev.children, next.children, path, out) {
        return
      }
      break
    }
  }
  for i in 0..<shared {
    path.push(i)
    diff_into(prev.children[i], next.children[i], path, out)
    path.pop() |> ignore
  }
  for i = before - 1; i >= shared; i = i - 1 {
    out.push(Remove(path=path.copy(), index=i))
  }
  for i in shared..<after {
    out.push(Insert(path=path.copy(), index=i, element=next.children[i]))
  }
}

///|
/// Reorder lists the old indexes that survive, in their new order.
/// New children are inserted left to right, so every subsequent patch
/// already uses the final path. Never move by a duplicate key.
fn diff_keyed(
  before : Array[Element],
  after : Array[Element],
  path : Array[Int32],
  out : Array[Patch],
) -> Bool {
  let positions : Map[String, Int32] = Map([])
  let unnamed = []
  for i, child in before {
    match child.key {
      None => unnamed.push(i)
      Some(key) => {
        if positions.contains(key) {
          return false
        }
        positions[key] = i
      }
    }
  }
  let seen : Map[String, Bool] = Map([])
  let mut cursor = 0
  let order = []
  let mut moved = false
  let matches = []
  for child in after {
    let old = match child.key {
      Some(key) => {
        if seen.contains(key) {
          return false
        }
        seen[key] = true
        positions.get(key)
      }
      None => {
        let index = unnamed.get(cursor)
        cursor += 1
        index
      }
    }
    matches.push(old)
    if old is Some(index) {
      if index != order.length() {
        moved = true
      }
      order.push(index)
    }
  }
  if order.is_empty() {
    return false
  }
  if order.length() != before.length() || moved {
    out.push(Reorder(path=path.copy(), order~))
  }
  for i, old in matches {
    match old {
      None => out.push(Insert(path=path.copy(), index=i, element=after[i]))
      Some(index) => {
        path.push(i)
        diff_into(before[index], after[i], path, out)
        path.pop() |> ignore
      }
    }
  }
  true
}

///|
/// Applies patches the way a renderer must. Tests use it to prove that
/// `apply(prev, diff(prev, next)) == next`.
///
/// ```mbt check
/// test {
///   let before : @tide.Node[Unit] = @tide.column([@tide.text("1 left")])
///   let after : @tide.Node[Unit] = @tide.column([
///     @tide.text("2 left"),
///     @tide.text("Milk"),
///   ])
///   let patches = @tide.diff(before.lower(), after.lower())
///   assert_eq(@tide.apply(before.lower(), patches), after.lower())
/// }
/// ```
pub fn apply(root : Element, patches : Array[Patch]) -> Element {
  let mut current = root
  for patch in patches {
    current = match patch {
      Replace(path~, element~) => rewrite(current, path[:], fn(_) { element })
      SetProp(path~, name~, value~) =>
        rewrite(current, path[:], fn(el) {
          let props = el.props.copy()
          props[name] = value
          { ..el, props, }
        })
      RemoveProp(path~, name~) =>
        rewrite(current, path[:], fn(el) {
          let props = el.props.copy()
          props.remove(name)
          { ..el, props, }
        })
      SetEvents(path~, events~) =>
        rewrite(current, path[:], fn(el) { { ..el, events, } })
      Reorder(path~, order~) =>
        rewrite(current, path[:], fn(el) {
          { ..el, children: order.map(fn(i) { el.children[i] }), }
        })
      Insert(path~, index~, element~) =>
        rewrite(current, path[:], fn(el) {
          let children = el.children.copy()
          children.insert(index, element)
          { ..el, children, }
        })
      Remove(path~, index~) =>
        rewrite(current, path[:], fn(el) {
          let children = el.children.copy()
          children.remove(index) |> ignore
          { ..el, children, }
        })
    }
  }
  current
}

///|
fn rewrite(
  el : Element,
  path : ArrayView[Int32],
  change : (Element) -> Element,
) -> Element {
  if path.length() == 0 {
    return change(el)
  }
  let children = el.children.copy()
  children[path[0]] = rewrite(children[path[0]], path[1:], change)
  { ..el, children, }
}
