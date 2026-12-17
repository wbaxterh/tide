Also imported: moonbitlang/core/json as @json. s[i].to_int() gives a UTF-16
code unit. Use #derive(@json.ToJson, @json.FromJson) before a stored struct.
Encode with ToJson::to_json(rows).stringify(). Decode inside a function:
let rows : Array[Entry] = @json.from_json(@json.parse(s)) catch { _ => [] }
Host starts app with your effects. Example shape (after sees updated model):
pub let effects : @tide.Effects[Model, Msg] = {
  at_start: [@tide.call("storage.get", {"key": "ledger"}, reply=fn(r) {
    match r {
      Ok(String(s)) => Some(Load(s))
      _ => None
    }
  })],
  after: fn(m, msg) { if ... {
    [@tide.tell("storage.set", {"key": "ledger", "value": ToJson::to_json(encoded_string)})]
  } else { [] } },
  listen: fn(_) { [] },
}
