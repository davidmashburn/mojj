/* Deterministic LP64 contract double, not OpenBLAS or a performance fixture. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int config_calls;
static int gemm_calls;

static void trace(const char *event) {
    const char *path = getenv("MOJJ_OPENBLAS_TRACE");
    if (!path) return;
    FILE *file = fopen(path, "a");
    if (!file) abort();
    fprintf(file, "%s config=%d gemm=%d\n", event, config_calls, gemm_calls);
    fclose(file);
}

__attribute__((constructor)) static void loaded(void) { trace("load"); }
__attribute__((destructor)) static void unloaded(void) { trace("unload"); }

int fixture_config_calls(void) { return config_calls; }
int fixture_gemm_calls(void) { return gemm_calls; }

#ifndef FIXTURE_NO_CONFIG
char *openblas_get_config(void) {
    ++config_calls;
#if defined(FIXTURE_NULL_CONFIG)
    return NULL;
#elif defined(FIXTURE_LONG_CONFIG)
    static char text[257];
    memset(text, 'x', 256);
    text[256] = 0;
    return text;
#elif defined(FIXTURE_ILP64)
    return "OpenBLAS 0.3.26 USE64BITINT TEST_DOUBLE";
#elif defined(FIXTURE_UNKNOWN)
    return "NotOpenBLAS 0.3.26 TEST_DOUBLE";
#elif defined(FIXTURE_NO_CBLAS)
    return "OpenBLAS 0.3.26 NO_CBLAS TEST_DOUBLE";
#else
    return "OpenBLAS 0.3.26 TEST_DOUBLE";
#endif
}
#endif

#ifndef FIXTURE_NO_GEMM
void cblas_dgemm(int layout, int ta, int tb, int m, int n, int k,
                 double alpha, const double *a, int lda, const double *b,
                 int ldb, double beta, double *c, int ldc) {
    ++gemm_calls;
    /* Rejection fixtures must NEVER be probed by invoking DGEMM. */
#if defined(FIXTURE_ILP64) || defined(FIXTURE_NO_CONFIG) || defined(FIXTURE_NULL_CONFIG) || defined(FIXTURE_LONG_CONFIG) || defined(FIXTURE_UNKNOWN) || defined(FIXTURE_NO_CBLAS)
    abort();
#endif
    if (layout != 101 || ta != 111 || tb != 111 || m <= 0 || n <= 0 || k <= 0 ||
        alpha != 1 || beta != 0 || lda != k || ldb != n || ldc != n ||
        a == c || b == c) abort();
    for (int i = 0; i < m; ++i) {
        for (int j = 0; j < n; ++j) {
            double total = 0;
            for (int t = 0; t < k; ++t) total += a[i * lda + t] * b[t * ldb + j];
            c[i * ldc + j] = total;
        }
    }
}
#endif
