// The iOS SDK has no <sys/random.h>, which the MoonBit runtime includes for
// getentropy. This stands in for it with the system's own random source.
#ifndef TIDE_SYS_RANDOM_H
#define TIDE_SYS_RANDOM_H

#include <stddef.h>
#include <stdlib.h>

static inline int tide_getentropy(void *buffer, size_t size) {
  arc4random_buf(buffer, size);
  return 0;
}
#define getentropy tide_getentropy

#endif
