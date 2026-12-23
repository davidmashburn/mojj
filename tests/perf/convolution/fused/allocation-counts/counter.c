/* Process-local, thread-scoped successful Mojo aligned-allocation events.
 * No heap allocation, printing, stack collection, or system settings here.
 */
#include <stddef.h>
#include <stdint.h>

#ifndef INTERPOSE_ALLOCATIONS
#error "Build explicitly with INTERPOSE_ALLOCATIONS=0 or 1"
#endif

static _Thread_local uint64_t events, requested_bytes, failures;
static _Thread_local int active;

void allocation_scope_begin(int enabled) {
    events = requested_bytes = failures = 0;
    active = enabled;
}

void allocation_scope_end(uint64_t *count, uint64_t *bytes, uint64_t *failed) {
    active = 0;
    *count = events;
    *bytes = requested_bytes;
    *failed = failures;
}

#if INTERPOSE_ALLOCATIONS
#if defined(__linux__)
/* Link the trial executable with --wrap=KGEN_CompilerRT_AlignedAlloc.
 * Only references linked into that executable go through this counter. */
extern void *__real_KGEN_CompilerRT_AlignedAlloc(size_t alignment, size_t bytes);

void *__wrap_KGEN_CompilerRT_AlignedAlloc(size_t alignment, size_t bytes) {
    void *result = __real_KGEN_CompilerRT_AlignedAlloc(alignment, bytes);
#else
extern void *KGEN_CompilerRT_AlignedAlloc(size_t alignment, size_t bytes);

static void *counted_alloc(size_t alignment, size_t bytes) {
    void *result = KGEN_CompilerRT_AlignedAlloc(alignment, bytes);
#endif
    if (active) {
        if (result != NULL) {
            events++;
            requested_bytes += bytes;
        } else {
            failures++;
        }
    }
    return result;
}

#if defined(__APPLE__)
/* The original call from this library resolves to the original implementation.
 * Other images' references are rebound by dyld. Only this child process changes.
 */
__attribute__((used, section("__DATA,__interpose")))
static const struct { const void *replacement, *original; } interpose = {
    (const void *)counted_alloc, (const void *)KGEN_CompilerRT_AlignedAlloc
};
#endif
#endif
