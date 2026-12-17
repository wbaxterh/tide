@tide.column(nodes, spacing=12, theme=theme) scopes a @tide.Theme:
{light:{accent:0x00675F,on_accent:0xFFFFFF,card:0xFFFFFF,border:0xCBDAD9},
 dark:{accent:0x70E1CF,on_accent:0x052622,card:0x152A30,border:0x375157},radius:16}
@tide.card(nodes) has spacing 12. row accepts spacing=8. text accepts
style=Title|Section|Metric|Caption and tone=Accent|Muted|Danger.
text_field accepts label="...". @tide.action("Save", key=id, on_tap=Save,
variant=Primary) supports Primary|Outline|Destructive|Ghost, selected=bool.
