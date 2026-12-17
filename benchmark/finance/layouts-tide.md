Use match or `if m.screen is Form`; == on custom enums needs #derive(Eq)
before the enum. @tide.positive_int(s,digits=6) -> Int32? checks positive
ASCII digits including leading zeros. Use these themed full screens:
@tide.edit_page("Edit",fields,cancel=Cancel,save=Save,error=if bad {"Invalid"} else {""})
supplies cancel, save, error IDs. @tide.summary_page("Summary",
("balance","Balance","\{net}"),[("income","Income","\{inc}"),("expenses","Expenses","\{out}")],
back=Back,subtitle=month) supplies back ID. Optional trailing=(id,label,msg).
Both use heading ID. Use short contextual labels and subtitles.
