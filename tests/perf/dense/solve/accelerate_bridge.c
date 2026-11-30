#define ACCELERATE_NEW_LAPACK
#include <Accelerate/Accelerate.h>
#include <stddef.h>
#include <stdio.h>

/* Current Accelerate LAPACK, LP64 integers. The runner records the linked ABI. */
int mojj_dgesv(int n, int nrhs, double *a, double *b, int *pivots) {
    int info = 0;
    dgesv_(&n, &nrhs, a, &n, pivots, b, &n, &info);
    return info;
}

int mojj_read_f64(const char *path, double *values, size_t count) {
    FILE *file = fopen(path, "rb");
    if (!file) return 1;
    size_t read_count = fread(values, sizeof(double), count, file);
    int extra = fgetc(file);
    fclose(file);
    return read_count == count && extra == EOF ? 0 : 2;
}
