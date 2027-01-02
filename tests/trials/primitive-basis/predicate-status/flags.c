/* Keep platform-specific flag values on the C side of the probe. */
#include <fenv.h>

int prepare_flags(int raised) {
    feclearexcept(FE_ALL_EXCEPT);
    if (raised) feraiseexcept(FE_INVALID | FE_INEXACT);
    return fetestexcept(FE_ALL_EXCEPT);
}

int read_flags(void) { return fetestexcept(FE_ALL_EXCEPT); }

int inexact_flag(void) { return FE_INEXACT; }
