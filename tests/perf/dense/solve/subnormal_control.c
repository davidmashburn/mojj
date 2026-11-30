/* Standalone scaling control: compile with clang -O3 -framework Accelerate.
 * Every system has the exact solution (1, 0) and condition number 3.
 * This bypasses the Mojo executable and its FFI bridge entirely.
 */
#define ACCELERATE_NEW_LAPACK
#include <Accelerate/Accelerate.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    const int exponents[] = {0, -900, -1022, -1023, -1030, -1050};
    puts("scale_exponent,info,x0,x1,finite");
    for (size_t i = 0; i < sizeof(exponents) / sizeof(exponents[0]); ++i) {
        int n = 2, nrhs = 1, info = -1, pivots[2] = {0, 0};
        double scale = ldexp(1.0, exponents[i]);
        double a[4] = {scale, scale / 2, scale / 2, scale};
        double b[2] = {scale, scale / 2};
        dgesv_(&n, &nrhs, a, &n, pivots, b, &n, &info);
        printf("%d,%d,%.17g,%.17g,%d\n", exponents[i], info,
               b[0], b[1], isfinite(b[0]) && isfinite(b[1]));
    }
    return 0;
}
