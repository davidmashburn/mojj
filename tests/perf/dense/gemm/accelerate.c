/* Experiment-only C ABI shim. One call crosses the FFI boundary for a whole
 * batch; each matrix still has an ordinary cblas_dgemm call. This is NOT a
 * library batched GEMM API. Build against the current SDK's new LAPACK ABI. */
#define ACCELERATE_NEW_LAPACK
#include <Accelerate/Accelerate.h>
#include <stdint.h>

int gemm_single_thread(void) {
    if (BLASSetThreading(BLAS_THREADING_SINGLE_THREADED) != 0) return -1;
    return BLASGetThreading() == BLAS_THREADING_SINGLE_THREADED ? 0 : -2;
}

int gemm_accelerate(const double *a, const double *b, double *c,
                     int64_t batch, int64_t m, int64_t k, int64_t n) {
    for (int64_t q = 0; q < batch; ++q) {
        cblas_dgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans,
                    (__LAPACK_int)m, (__LAPACK_int)n, (__LAPACK_int)k,
                    1.0, a + q*m*k, (__LAPACK_int)k,
                    b + q*k*n, (__LAPACK_int)n,
                    0.0, c + q*m*n, (__LAPACK_int)n);
    }
    return 0;
}
