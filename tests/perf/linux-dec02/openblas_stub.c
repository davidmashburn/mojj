/* Correctness-only LP64 CBLAS ABI fixture. Never use for performance results. */
#include <assert.h>
int openblas_get_num_threads(void) { return 1; }
const char *openblas_get_config(void) { return "MOJJ_TEST_STUB_LP64_NOT_OPENBLAS"; }
void cblas_dgemm(int order, int ta, int tb, int m, int n, int k,
                 double alpha, const double *a, int lda, const double *b,
                 int ldb, double beta, double *c, int ldc) {
    assert(order == 101 && ta == 111 && tb == 111);
    assert(m > 0 && n > 0 && k > 0 && lda == k && ldb == n && ldc == n);
    assert(alpha == 1 && beta == 0);
    for (int i = 0; i < m; ++i)
        for (int j = 0; j < n; ++j) {
            double sum = 0;
            for (int t = 0; t < k; ++t) sum += a[i * lda + t] * b[t * ldb + j];
            c[i * ldc + j] = sum;
        }
}
