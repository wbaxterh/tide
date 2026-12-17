@json imported. s[i].to_int() gives a UTF-16 unit. Use #derive(@json.ToJson,
@json.FromJson) before stored structs. Host starts with your effects:
pub let effects : @tide.Effects[Model, Msg] = @tide.persist("ledger",
  restore=fn(r : Result[Array[Entry]?, String]) { Loaded(r) },
  save=fn(m,msg) { if ... { Some(m.entries) } else { None } })
Save sees updated model. Wait for Loaded before edits. Ok(None) starts empty.
@tide.page("Ledger", nodes, title_key="heading") handles the full visual
theme, title and spacing. @tide.card(nodes), @tide.empty_state(title, detail),
@tide.summary_card(label, value, key=id) puts the ID on the large value.
@tide.selector([(id,label,msg),...], selected=id) for short filter rows.
@tide.action(label,key=id,on_tap=msg,variant=Primary) supports Outline and
Destructive too. row accepts spacing=8, text_field label="...", text tone=Danger.
