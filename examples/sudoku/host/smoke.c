// Embeds the Sudoku core the way a native renderer does: start the
// runtime, read the first screen, send events, read patches.
#include <moonbit.h>
#include <stdio.h>
#include <string.h>

moonbit_bytes_t tide_first_frame(void);
moonbit_bytes_t tide_handle(moonbit_bytes_t request);

// Sends one request and reports whether the reply starts with `expect`.
static int exchange(const char *request, const char *expect) {
  int32_t size = (int32_t)strlen(request);
  moonbit_bytes_t in = moonbit_make_bytes_raw(size);
  memcpy(in, request, (size_t)size);
  moonbit_bytes_t out = tide_handle(in); // tide_handle releases `in`
  int32_t length = Moonbit_array_length(out);
  int ok = (size_t)length >= strlen(expect) &&
           memcmp(out, expect, strlen(expect)) == 0;
  printf("%s %s\n  -> %.*s%s\n", ok ? "ok  " : "FAIL", request,
         length > 100 ? 100 : length, out, length > 100 ? "..." : "");
  moonbit_decref(out);
  return ok;
}

int main(void) {
  moonbit_init();

  moonbit_bytes_t frame = tide_first_frame();
  int32_t length = Moonbit_array_length(frame);
  const char *start = "{\"version\":0,\"tree\":{\"kind\":\"Column\"";
  int ok = (size_t)length > strlen(start) &&
           memcmp(frame, start, strlen(start)) == 0;
  printf("%s first frame, %d bytes\n", ok ? "ok  " : "FAIL", length);
  moonbit_decref(frame);

  // Path [1,2] is the Hard button in the difficulty row.
  ok &= exchange("{\"version\":0,\"path\":[1,2],\"event\":\"Tap\"}",
                 "{\"version\":1,\"patches\":[");
  ok &= exchange("{\"version\":0,\"path\":[1,2],\"event\":\"Tap\"}",
                 "{\"version\":1,\"error\":\"stale\"}");
  // The app asked for its saved game in the first frame. There is none.
  ok &= exchange("{\"result\":0,\"ok\":null}", "{\"version\":1,\"patches\":[]}");
  ok &= exchange("{\"result\":0,\"ok\":null}",
                 "{\"version\":1,\"error\":\"no such call\"}");
  ok &= exchange("garbage", "{\"version\":1,\"error\":\"bad request: not JSON\"}");

  puts(ok ? "native smoke passed" : "native smoke FAILED");
  return ok ? 0 : 1;
}
