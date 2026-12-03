#include <stdint.h>
static int64_t ops, raw;
int64_t diag_op(void) {return ++ops;}
int64_t diag_raw(void) {return ++raw;}
int64_t diag_ops(void) {return ops;}
int64_t diag_raws(void) {return raw;}
int64_t diag_reset(void) {ops=0;raw=0;return 0;}
