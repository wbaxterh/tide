///|
/// One remote resource in the model. Only subscribe while Loading.
/// Leaving Loading stops the request, including when the user cancels.
#derive(Debug)
pub(all) enum Remote[T] {
  Idle
  Loading
  Failed(String)
  Ready(T)
}

///|
/// One HTTP response as bytes. Keep this subscription in `Effects.listen`
/// until its message arrives. Drop it to cancel. Change `key` to replace
/// an in-flight request even when the URL is unchanged. Non-2xx responses
/// return an error. Hosts limit downloads to 1 MiB and do not follow redirects.
///
/// ```mbt check
/// test {
///   let request = @tide.http(
///     "https://example.org/upload",
///     verb="POST",
///     body=b"abc",
///     headers={ "Content-Type": "application/octet-stream" },
///     reply=fn(r) { r },
///   )
///   assert_eq(
///     (request.on_event)({ "status": 200, "body": "AP8=" }),
///     Some(Ok(b"\x00\xff")),
///   )
/// }
/// ```
pub fn[Msg] http(
  url : String,
  verb~ : String = "GET",
  headers~ : Map[String, String] = Map([]),
  body? : Bytes,
  timeout_ms~ : Int32 = 15000,
  key~ : String = "",
  reply~ : (Result[Bytes, String]) -> Msg,
) -> Sub[Msg] {
  let args : Json = {
    "url": ToJson::to_json(url),
    "method": ToJson::to_json(verb),
    "headers": ToJson::to_json(headers),
    "body": match body {
      None => Json::null()
      Some(bytes) => Json::string(@base64.encode(bytes, padding=true))
    },
    "timeout": ToJson::to_json(timeout_ms.clamp(min=1, max=120000)),
    "key": ToJson::to_json(key),
  }
  listen("http.request", args, on_event=fn(value) {
    let result : Result[Bytes, String] = match value {
      { "error": String(reason), .. } => Err(reason)
      { "status": Number(status, ..), .. } if status < 200 || status >= 300 =>
        Err("HTTP \{status.to_int()}")
      { "status": Number(_, ..), "body": String(data), .. } =>
        Ok(@base64.decode(data)) catch {
          _ => Err("Invalid response")
        }
      _ => Err("Invalid response")
    }
    Some(reply(result))
  })
}

///|
/// Decode a GET response as UTF-8 JSON into the type expected by `reply`.
/// Retry by moving the model back to Loading after a failure.
///
/// ```mbt check
/// test {
///   let sub = @tide.get_json("https://example.org/count", reply=fn(
///     r : Result[Int32, String],
///   ) {
///     r
///   })
///   assert_eq((sub.on_event)({ "status": 200, "body": "NDI=" }), Some(Ok(42)))
///   assert_eq((sub.on_event)({ "status": 503 }), Some(Err("HTTP 503")))
/// }
/// ```
pub fn[Msg, T : @json.FromJson] get_json(
  url : String,
  headers~ : Map[String, String] = Map([]),
  timeout_ms~ : Int32 = 15000,
  key~ : String = "",
  reply~ : (Result[T, String]) -> Msg,
) -> Sub[Msg] {
  http(url, headers~, timeout_ms~, key~, reply=fn(result) {
    match result {
      Err(reason) => reply(Err(reason))
      Ok(bytes) => {
        let decoded : Result[T, String] = Ok(
          @json.from_json(@json.parse(@utf8.decode(bytes))),
        ) catch {
          _ => Err("Invalid JSON response")
        }
        reply(decoded)
      }
    }
  })
}

///|
/// Render a small remote list with load, cancel, retry and refresh actions.
/// `Failed` should contain a message suitable for the user, not raw server text.
///
/// ```mbt check
/// test {
///   let data : @tide.Remote[Array[String]] = Ready([])
///   let n = @tide.remote_list("Places", data, load=1, cancel=0, row=fn(s) {
///     @tide.text(s)
///   })
///   assert_true(n.lower().find(fn(e) { e.key == Some("refresh") }) is Some(_))
/// }
/// ```
pub fn[T, Msg] remote_list(
  title : String,
  data : Remote[Array[T]],
  load~ : Msg,
  cancel~ : Msg,
  row~ : (T) -> Node[Msg],
  empty~ : String = "Nothing here yet",
  style~ : PageStyle = ocean(),
) -> Node[Msg] {
  let content = match data {
    Idle => [action("Load", key="load", on_tap=load)]
    Loading =>
      [
        card([progress("Loading…", key="loading")]),
        action("Cancel", variant=Outline, key="cancel", on_tap=cancel),
      ]
    Failed(reason) =>
      [
        card([
          text("Could not load", style=Section, tone=Danger),
          text(reason, key="error"),
        ]),
        action("Retry", key="retry", on_tap=load),
      ]
    Ready(items) => {
      let nodes = [
        action("Refresh", key="refresh", variant=Outline, on_tap=load),
      ]
      if items.is_empty() {
        nodes.push(card([text(empty, key="empty", tone=Muted)]))
      } else {
        for item in items {
          nodes.push(row(item))
        }
      }
      nodes
    }
  }
  page(title, content, style~, title_key="heading")
}
