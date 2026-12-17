---
id: network
title: Fetch a list
description: Load typed JSON, cancel an in-flight request and recover from errors.
---

The [surf report example](https://github.com/wbaxterh/tide/tree/main/examples/reports)
shows three beaches. The sample server fails the first request, returns
an empty list on retry, then supplies rows on refresh. Its fourth response
is slow so you can try Cancel. The data is fictional.

![Android surf report in loading, failed, empty, cancelled and populated states](/img/reports-android.png)

The Android 15 emulator ran the five states above. The SwiftUI host
and its test are included; the iOS Simulator result is pending.

## Keep the request in the model

Use `Remote[Array[Report]]` for the state. Start in `Loading`. Derive
`@json.FromJson` on `Report`, and give the `Received` message a
`Result[Array[Report], String]` payload. That tells the decoder what
shape to expect.

```moonbit
listen: fn(state) {
  match state {
    Loading => [
      @tide.get_json("https://example.org/reports",
        headers={ "Accept": "application/json" },
        timeout_ms=15000, reply=fn(result) { Received(result) }),
    ]
    _ => []
  }
}
```

Only the loading screen asks for a subscription. On success switch to
`Ready(rows)` and on failure switch to `Failed(message)`. Map Cancel to
`Idle`; map Load, Retry and Refresh to `Loading`. `remote_list` supplies
those controls and the empty state. The app supplies the row:

```moonbit
@tide.remote_list("Surf report", state, load=Load, cancel=Cancel,
  empty="No reports today", row=fn(report) {
    @tide.card([
      @tide.text(report.beach, style=Section),
      @tide.text(report.swell, tone=Accent, style=Metric),
    ])
  })
```

Removing the subscription cancels the host operation. The runtime ignores
late replies using the subscription ID. An unchanged subscription stays
open across unrelated updates. Use a distinct `key` for each simultaneous
request, or change it to restart a request while still loading.
Cancelling a write cannot undo work already accepted by a server.

## Request limits

- `get_json` expects a 2xx response containing UTF-8 JSON matching the
  target type. An empty array is valid. An empty body is not JSON.
- `http` accepts `verb`, `headers` and an optional `Bytes` body and returns
  `Result[Bytes, String]` through `reply`. Use GET without a body, POST,
  PUT, PATCH or DELETE. The bridge encodes binary data as base64.
- Use HTTPS. The local demo uses loopback HTTP and an Android debug-only
  network policy. The preview also follows browser CORS rules.
- Downloads are limited to 1 MiB. The default timeout is 15 seconds,
  clamped to 1 through 120,000 milliseconds. Redirects are not followed.
  The API does not expose response headers or error bodies.

## Run locally

![Three sample beach reports in the browser's iOS and Android skins](/img/reports-preview.png)

For a browser demo run `python3 scripts/reports-server.py` in one terminal.
In another, from the project root:

```bash
scripts/preview-build.sh _build/reports-preview reports
python3 -m http.server 8080 --bind 127.0.0.1 --directory _build/reports-preview
```

Open `http://127.0.0.1:8080`. Restart the fixture to reset the sequence.
Stop it before running the Android check, which starts its own server
and forwards port 8765 with `adb reverse` on the test emulator.

```bash
scripts/android-build.sh debug reports
python3 scripts/android-reports-check.py
python3 scripts/android-reports-check.py --audit
```

For the iOS Simulator, start a fresh fixture on the Mac and run
`scripts/ios-build.sh reports` followed by `scripts/ios-touch.sh reports`.
Build Sudoku again afterwards to restore the default app.
