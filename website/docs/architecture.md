---
id: architecture
title: Architecture
description: How app code, the core and the native renderers fit together.
---

## Layers

```mermaid
flowchart LR
  app["App code: init, update, view"] --> core["Core: lower, diff, dispatch"]
  core -- "first screen, then patches" --> renderer["Renderer: SwiftUI or Compose"]
  renderer -- "events with a version" --> core
```

| Layer | What it does | State |
|---|---|---|
| App code | `init`, `update`, `view` in MoonBit | works |
| Core | turns the view into plain data, diffs it, routes events | works |
| Renderer | draws the tree with the platform's own controls | Jetpack Compose on Android, SwiftUI on iOS |

## The app shape

```moonbit
pub(all) struct App[Model, Msg] {
  init : Model
  update : (Model, Msg) -> Model
  view : (Model) -> Node[Msg]
}
```

State lives in the model. Logic lives in `update`. `view` is pure. There is no
other place to put any of them.

## Components

The set is closed: `column`, `row`, `list`, `text`, `button`, `text_field`,
`toggle`, `image`, `spacer`. A new kind has to be drawn by every renderer, so
adding one is a design change.

Text and buttons take a `tone`: `Plain`, `Strong`, `Muted`, `Accent` or
`Danger`. A tone says what something means. Each renderer maps it to the
platform's own colors and weights.

## Wire format

The core sends a renderer the first screen as JSON:

```json
{"kind":"Button","key":"erase","props":{"text":["Str","Erase"]},"events":["Tap"],"children":[]}
```

After every event it sends a list of patches. A `path` is the list of child
indexes from the root:

```json
[["SetProp",{"path":[1,0],"name":"value","value":["Str","Wax the board"]}]]
```

Patch kinds: `Replace`, `SetProp`, `RemoveProp`, `SetEvents`, `Insert`,
`Remove`, `Reorder`. `moon run cmd/main` prints a real stream for the todo example.

## Stable keys

Give each movable row a key that belongs to the record, such as its database
ID. A position changes when you sort. An editable title changes when you
type. Neither makes a good key.

```moonbit
@tide.list(items.map(fn(item) {
  @tide.text(item.title, key=item.id)
}))
```

Keys identify children of one parent. Unkeyed children match each other in
relative order. If either sibling group repeats a key, Tide matches that
group by position. A different kind creates a new node even under the same key.

For example, moving `[a, b, c]` to `[c, a]` sends:

```json
[["Reorder", {"path": [], "order": [2, 0]}]]
```

Read the indexes from the **old** children before changing the array. Keep
those objects in the given order and drop the omitted ones. New children
arrive as `Insert` patches from left to right. Later edits use the new
paths. A pure reorder sends no row contents. The index array still grows
with the number of children.

Compose keys its child groups by the retained node. SwiftUI uses that
object's identity in `ForEach`. The preview keeps the same screen nodes,
recreates the DOM and restores the active field by node identity.
Build the core and renderer together: older hosts don't understand `Reorder`.

## The native interface

On a phone the core is a native library with two C functions. Both take and
return UTF-8 JSON, so every platform shares one contract:

| Function | Does |
|---|---|
| `tide_first_frame()` | returns the first screen and its version |
| `tide_handle(request)` | takes one event, returns patches or an error |

```json
{"version":0,"path":[1,2],"event":"Tap"}
```

```json
{"version":1,"patches":[["SetProp",{"path":[1,2],"name":"tone","value":["Str","accent"]}]]}
```

A refused event comes back as `{"version":1,"error":"stale"}` and the renderer
keeps its screen. `scripts/native-smoke.sh` builds the Sudoku core this way and
drives it from C.

## Event versioning

A path only means something on the screen the user was looking at. If patches
are still in flight when the user taps, the path can point at a different node
on the core's newer screen.

So every screen has a version. The renderer sends the version it has drawn with
each event, and the core refuses an event from an older screen with `Stale`
instead of routing it to the wrong node.

This rule came out of the [protocol model](./verification#protocol-model),
which finds the misrouted tap in two steps when the check is removed.

## Reaching the phone

The core cannot touch the device. It asks the host to, by name:

```moonbit
@tide.call("storage.get", { "key": "game" }, reply=fn(result) { ... })
@tide.tell("storage.set", { "key": "game", "value": saved })
```

An app lists its calls in `Effects`: `at_start` runs once at launch, and
`after(model, msg)` runs after every message. `update` stays pure.

Calls leave in the reply as `"calls":[{"id":0,"name":"storage.get",...}]`.
The host finds the module named before the dot, runs real Kotlin or Swift,
and answers with `{"result":0,"ok":...}` or `{"result":0,"error":"..."}`.
The answer becomes an ordinary message.

A module is one small class per platform (`TideModule` on Android), so any
API the platform language can call is reachable. Tests answer calls with
`rt.answer("storage.get", Ok(...))`, with no phone involved.

Streams work the same way for things that happen more than once. The app
says what it wants to hear about in its current state:

```moonbit
listen: fn(model) {
  if model.in_front { [@tide.listen("clock.every", { "ms": 1000 }, on_event=...)] } else { [] }
}
```

The runtime compares that list after every message and tells the host which
streams to start and stop, so a timer or sensor cannot be left running by
mistake. Events arrive as `{"signal":2,"value":...}`. One that arrives after
its stream was stopped is dropped.

An [HTTP request](./network) uses this same lifecycle for a single result.
The host starts work on `listen` and cancels it on `unlisten`. The core
decodes the response and converts it into an ordinary message. Changing
the request arguments replaces the subscription and its ID.

Two limits. Work that must happen every frame (gestures, animation, camera
frames) belongs on the native side, not across this bridge. And a node
drawn entirely by native code (a map, a camera preview) is not built yet.

## Known gaps

- HTTP buffers small responses. Streaming downloads and WebSockets are not supported.
- Apps cannot register custom native views such as maps or camera previews.
- `Stack` lives in the model. The host receives only the current page and
  its depth. Back sends the same tap as the visible header button, so the
  app decides whether to pop or ask for confirmation. There are no tabs or
  deep links yet.
