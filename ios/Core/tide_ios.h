// The MoonBit core as Swift sees it. UTF-8 JSON in, UTF-8 JSON out.
// The core is single threaded: call these from the main thread only.
#ifndef TIDE_IOS_H
#define TIDE_IOS_H

#include <stdint.h>

/// The first screen. Returns a malloc'd, NUL-terminated string the caller frees.
char *tide_ios_first_frame(void);

/// One message in, one reply out. Returns a malloc'd, NUL-terminated string the caller frees.
char *tide_ios_handle(const char *request, int32_t length);

#endif
