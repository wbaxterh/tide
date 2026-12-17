MoonBit 1.0. @json and @tide imported. ///| between declarations.
pub(all) struct Model, pub(all) enum Msg. pub let app : @tide.App[Model,Msg] = { init: {...}, update, view }
Use #derive(@json.ToJson,@json.FromJson) before Entry. Draft uses strings.
Model field ed : @tide.Editor[Entry,Draft] init @tide.Editor::new(fn(e : Entry){e.title},waiting=true).
Msg case Form(@tide.EditEvent[Entry,Draft]). Pure update returns model with
ed: m.ed.update(event,fill=fn(old : Entry?){...},parse=fn(d){...})
fill returns Draft; parse returns Ok(entry) or Err("Invalid"). s.trim().to_owned(), @tide.positive_int(s,digits=6)->Int32?, "\{n}".
view returns @tide.Node[Msg]. m.ed.page("Ledger",fn(ev){Form(ev)},controls=[...],visible=fn(e){...},describe=fn(e){...},fields=fn(d){[InputText("title","Title",d.title,fn(s){{..d,title:s}}),...,Choices("Category",pairs,d.category,fn(s){{..d,category:s}})]})
pairs are (id,label). Handles list, empty, CRUD, duplicate keys, cancel, error and all required IDs. describe returns exact row string.
@tide.selector([(id,label,msg)],selected=id), @tide.action(label,key=id,on_tap=msg,variant=Outline), @tide.card(nodes), @tide.text(s).
m.ed.records.items() returns array. @tide.summary_page(title,("balance","Balance",value),[(id,label,value)],back=Back,subtitle=month) values strings.
pub let effects : @tide.Effects[Model,Msg] = @tide.persist("ledger",restore=fn(r : Result[Array[Entry]?,String]){Form(Loaded(r))},save=fn(m,msg){match msg { Form(_) if m.ed.changed => m.ed.records.snapshot(); _ => None }})
