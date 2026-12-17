MoonBit 1.0, @tide and @json imported. Separate declarations with ///|.
pub(all) struct Model, pub(all) enum Msg. Match enums (== needs #derive(Eq)).
pub let app : @tide.App[Model,Msg] = { init: {...}, update, view }
Pure update(Model,Msg)->Model; view(Model)->@tide.Node[Msg].
#derive(@json.ToJson,@json.FromJson) before stored structs.
pub let effects : @tide.Effects[Model,Msg] = @tide.persist("ledger",
 restore=fn(r : Result[Array[Entry]?,String]) { Loaded(r) },
 save=fn(m,msg) { if ... { Some(m.entries) } else { None } })
Wait for load. Save sees updated model. s.trim().to_owned(), "\{n}".
Prefix helpers with @tide. positive_int(s,digits=6)->Int32? validates amount.
Themed screens:
page(title,nodes,title_key="heading"), edit_page(title,fields,cancel=Cancel,save=Save,error=if bad {"Invalid"} else {""}) wraps fields, IDs cancel/save/error.
summary_page(title,("balance","Balance",value),[(id,label,value)],back=Back,subtitle=month) values strings, ID back.
card(nodes), row(nodes,spacing=8), empty_state(title,detail), text(s,key=id),
text_field(s,key=id,label=label,on_input=fn(s){...}), selector([(id,label,msg)],selected=id),
action(label,key=id,on_tap=msg,variant=Primary) or Outline/Destructive.
