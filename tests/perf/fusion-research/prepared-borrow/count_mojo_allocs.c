/* Count Mojo allocations requested by the evaluating thread. Rebinding is confined to this process. */
#include <stddef.h>
#include <stdint.h>
extern void *KGEN_CompilerRT_AlignedAlloc(size_t align, size_t bytes);
static _Thread_local uint64_t count, total;
static _Thread_local int active;
void start_measuring(void) {
    count = 0;
    total = 0;
    active = 1;
}
void stop_measuring(uint64_t *calls, uint64_t *bytes) {
    active = 0;
    *calls = count;
    *bytes = total;
}
static void *measured_alloc(size_t align, size_t bytes) {
    if (active) {
        count++;
        total += bytes;
    }
    return KGEN_CompilerRT_AlignedAlloc(align, bytes);
}
__attribute__((used, section("__DATA,__interpose")))
static const struct {const void *replacement, *original;} interpose =
    {(const void *)measured_alloc, (const void *)KGEN_CompilerRT_AlignedAlloc};
