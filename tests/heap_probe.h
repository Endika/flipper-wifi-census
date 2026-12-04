#pragma once

#include <malloc.h>
#include <stddef.h>

// Bytes the allocator holds for the program. A routine that must give its memory back is run in
// a loop: a leak makes this grow with every pass, a correct one leaves it where it was.
static inline size_t heap_in_use(void) {
    return mallinfo2().uordblks;
}

#define HEAP_PASSES 64
#define HEAP_SLACK 512
