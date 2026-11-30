/* macOS-only benchmark bridge; no production library dependency. */
#define ACCELERATE_NEW_LAPACK
#include <Accelerate/Accelerate.h>
#include <stdint.h>
#include <sys/resource.h>

int mojj_diagonal_gemm(int32_t m, int32_t k, int32_t n,
                       const double *a, const double *b, double *c, double *out) {
    cblas_dgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans,
                m, n, k, 1.0, a, k, b, n, 0.0, c, n);
    int32_t count = m < n ? m : n;
    for (int32_t i = 0; i < count; ++i) out[i] = c[(size_t)i * n + i];
    return 0;
}

uint64_t mojj_diagonal_maxrss(void) {
    struct rusage r;
    getrusage(RUSAGE_SELF, &r);
    return (uint64_t)r.ru_maxrss; /* Bytes on macOS. */
}
