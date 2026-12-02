/* Manufacture and observe an initially clear or raised caller invalid flag. */
#include <fenv.h>
void prepare_invalid(int raised) {
    feclearexcept(FE_INVALID);
    if (raised) feraiseexcept(FE_INVALID);
}
int read_invalid(void) { return !!fetestexcept(FE_INVALID); }
