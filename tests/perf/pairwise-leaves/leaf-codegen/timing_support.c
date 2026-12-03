#include <stdint.h>
/* Separate translation unit, no LTO. Opaque to Mojo, including memory effects. */
static uint64_t state, count, errors, last;
int64_t bench_native(void) {
#if defined(__linux__) && defined(__x86_64__)
    return 1;
#else
    return 0;
#endif
}
int64_t bench_barrier(const void *p) {
    __asm__ __volatile__("" : : "r"(p) : "memory");
    return 0;
}
uint64_t bench_reset(void) { state=count=errors=last=0; return 0; }
uint64_t bench_sink(uint64_t bits, uint64_t oracle) {
    state=((state<<7)|(state>>57)) ^ bits ^ (UINT64_C(0x9e3779b97f4a7c15)+count);
    last=bits; errors+=(bits!=oracle); ++count; return state;
}
uint64_t bench_get(int64_t which) {
    switch(which) {case 0:return state;case 1:return count;case 2:return errors;case 3:return last;default:return UINT64_MAX;}
}
