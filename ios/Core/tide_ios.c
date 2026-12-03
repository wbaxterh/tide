// Shim between Swift and the MoonBit core. The iOS twin of android's tide_jni.c.
#include "tide_ios.h"

#include <moonbit.h>
#include <stdlib.h>
#include <string.h>

moonbit_bytes_t tide_first_frame(void);
moonbit_bytes_t tide_handle(moonbit_bytes_t request);

static int started = 0;

static char *to_c(moonbit_bytes_t bytes) {
  int32_t length = (int32_t)Moonbit_array_length(bytes);
  char *out = malloc((size_t)length + 1);
  memcpy(out, bytes, (size_t)length);
  out[length] = 0;
  moonbit_decref(bytes);
  return out;
}

char *tide_ios_first_frame(void) {
  if (!started) {
    moonbit_init();
    started = 1;
  }
  return to_c(tide_first_frame());
}

char *tide_ios_handle(const char *request, int32_t length) {
  moonbit_bytes_t in = moonbit_make_bytes_raw(length);
  memcpy(in, request, (size_t)length);
  return to_c(tide_handle(in)); // tide_handle releases `in`
}
