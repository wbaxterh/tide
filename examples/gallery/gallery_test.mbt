///|
/// The gallery's first screen: every component, with the props and events
/// a renderer is sent for each (spec V-04).
test "first screen holds every component in its resting state" {
  let rt = @tide.Runtime::start(@gallery.app)
  inspect(
    rt.element().outline(),
    content=(
      #|Column spacing=12
      #|  Text #title "Gallery" tone="strong" heading=true
      #|  Text #text-plain "Plain text"
      #|  Text #text-muted "Muted text" tone="muted"
      #|  Text #text-accent "Accent text" tone="accent"
      #|  Text #text-danger "Danger text" tone="danger"
      #|  Text #text-center "In the middle" align="center"
      #|  Text #text-end "At the end" align="end"
      #|  Text #text-spoken "3/9" label="3 of 9"
      #|  Row spacing=8
      #|    Button #count "Count" actions="Clear the count" on:tap on:act
      #|    Button #clear "Clear" tone="danger" disabled=true
      #|  Text #taps "Tapped 0 times"
      #|  Row spacing=8
      #|    Button #pick-One "One" tone="accent" selected=true on:tap
      #|    Button #pick-Two "Two" on:tap
      #|  Row spacing=8
      #|    Button #shade-flat "Flat" on:tap
      #|    Button #shade-tint "Tint" shade="tint" on:tap
      #|    Button #shade-mid "Mid" shade="mid" on:tap
      #|    Button #shade-fill "Fill" shade="fill" on:tap
      #|    Button #plus "+1" label="Add one" on:tap
      #|  TextField #name "Name" value="" placeholder="Your name" on:input
      #|  Text #hello "Nobody yet"
      #|  TextField #name-off "Status" value="Set by the app" placeholder="" label="A field that is off" disabled=true
      #|  Row spacing=8
      #|    Toggle #wifi "Wi-Fi" on=false on:switch
      #|    Toggle #locked "Locked" on=true label="Locked on" disabled=true
      #|  Text #wifi-status "Wi-Fi is off"
      #|  Image #wave url="" label="A wave"
      #|  Progress #connecting "Connecting"
      #|  Progress #download "Downloading" percent=40
      #|  Spacer
      #|  Grid #grid columns=2 spacing=8
      #|    Button #cell-1 "Cell 1" on:tap
      #|    Button #cell-2 "Cell 2" on:tap
      #|    Button #cell-3 "Cell 3" on:tap
      #|    Button #cell-4 "Cell 4" on:tap
      #|  List #rows
      #|    Text #row-1 "Row 1"
      #|    Text #row-2 "Row 2"
      #|    Text #row-3 "Row 3"
      #|
    ),
  )
}

///|
/// Each control reports to the core, and the screen says so (spec I-03).
test "a tap, a choice, typing and a switch each change the screen" {
  let rt = @tide.Runtime::start(@gallery.app)
  rt.tap("count")
  rt.tap("count")
  rt.tap("pick-Two")
  rt.type_text("name", "Wes")
  rt.switch("wifi", true)
  inspect(
    rt.element().outline(),
    content=(
      #|Column spacing=12
      #|  Text #title "Gallery" tone="strong" heading=true
      #|  Text #text-plain "Plain text"
      #|  Text #text-muted "Muted text" tone="muted"
      #|  Text #text-accent "Accent text" tone="accent"
      #|  Text #text-danger "Danger text" tone="danger"
      #|  Text #text-center "In the middle" align="center"
      #|  Text #text-end "At the end" align="end"
      #|  Text #text-spoken "3/9" label="3 of 9"
      #|  Row spacing=8
      #|    Button #count "Count" actions="Clear the count" on:tap on:act
      #|    Button #clear "Clear" tone="danger" on:tap
      #|  Text #taps "Tapped 2 times"
      #|  Row spacing=8
      #|    Button #pick-One "One" on:tap
      #|    Button #pick-Two "Two" tone="accent" selected=true on:tap
      #|  Row spacing=8
      #|    Button #shade-flat "Flat" on:tap
      #|    Button #shade-tint "Tint" shade="tint" on:tap
      #|    Button #shade-mid "Mid" shade="mid" on:tap
      #|    Button #shade-fill "Fill" shade="fill" on:tap
      #|    Button #plus "+1" label="Add one" on:tap
      #|  TextField #name "Name" value="Wes" placeholder="Your name" on:input
      #|  Text #hello "Hello, Wes"
      #|  TextField #name-off "Status" value="Set by the app" placeholder="" label="A field that is off" disabled=true
      #|  Row spacing=8
      #|    Toggle #wifi "Wi-Fi" on=true on:switch
      #|    Toggle #locked "Locked" on=true label="Locked on" disabled=true
      #|  Text #wifi-status "Wi-Fi is on"
      #|  Image #wave url="" label="A wave"
      #|  Progress #connecting "Connecting"
      #|  Progress #download "Downloading" percent=40
      #|  Spacer
      #|  Grid #grid columns=2 spacing=8
      #|    Button #cell-1 "Cell 1" on:tap
      #|    Button #cell-2 "Cell 2" on:tap
      #|    Button #cell-3 "Cell 3" on:tap
      #|    Button #cell-4 "Cell 4" on:tap
      #|  List #rows
      #|    Text #row-1 "Row 1"
      #|    Text #row-2 "Row 2"
      #|    Text #row-3 "Row 3"
      #|
    ),
  )
}

///|
/// A named action reaches the core like a tap does (spec I-09).
test "the count's named action clears it" {
  let rt = @tide.Runtime::start(@gallery.app)
  rt.tap("count")
  rt.act("count", "Clear the count")
  inspect(
    rt.read("taps"),
    content=(
      #|Tapped 0 times
    ),
  )
}

///|
/// A disabled control has no handler, so the core refuses its events
/// whatever a renderer sends (spec C-03, C-05).
test "the core refuses a disabled button, field and toggle" {
  let rt = @tide.Runtime::start(@gallery.app)
  let refused = fn(result : Result[Unit, @tide.DispatchError]) -> Bool {
    result is Err(NotListening(_, _))
  }
  assert_true(refused(Ok(rt.tap("clear")) catch { e => Err(e) }))
  assert_true(refused(Ok(rt.type_text("name-off", "x")) catch { e => Err(e) }))
  assert_true(refused(Ok(rt.switch("locked", false)) catch { e => Err(e) }))
}
