"""Direct scaled Cephes I0e; never forms exp(abs(x)) or unscaled I0.

Translated from SciPy 1.18.0's XSF commit
f7b85f505a94fd398024478d2e747b01dd2d7a6d, cephes/i0.h and chbevl.h.
See THIRD_PARTY_NOTICES.txt for XSF and bundled Cephes licenses.
"""

# /* Translated into C++ by SciPy developers in 2024.
#  * Original header with Copyright information appears below.
#  */
#
# /*                                                     i0.c
#  *
#  *     Modified Bessel function of order zero
#  *
#  *
#  *
#  * SYNOPSIS:
#  *
#  * double x, y, i0();
#  *
#  * y = i0( x );
#  *
#  *
#  *
#  * DESCRIPTION:
#  *
#  * Returns modified Bessel function of order zero of the
#  * argument.
#  *
#  * The function is defined as i0(x) = j0( ix ).
#  *
#  * The range is partitioned into the two intervals [0,8] and
#  * (8, infinity).  Chebyshev polynomial expansions are employed
#  * in each interval.
#  *
#  *
#  *
#  * ACCURACY:
#  *
#  *                      Relative error:
#  * arithmetic   domain     # trials      peak         rms
#  *    IEEE      0,30        30000       5.8e-16     1.4e-16
#  *
#  */
# /*							i0e.c
#  *
#  *	Modified Bessel function of order zero,
#  *	exponentially scaled
#  *
#  *
#  *
#  * SYNOPSIS:
#  *
#  * double x, y, i0e();
#  *
#  * y = i0e( x );
#  *
#  *
#  *
#  * DESCRIPTION:
#  *
#  * Returns exponentially scaled modified Bessel function
#  * of order zero of the argument.
#  *
#  * The function is defined as i0e(x) = exp(-|x|) j0( ix ).
#  *
#  *
#  *
#  * ACCURACY:
#  *
#  *                      Relative error:
#  * arithmetic   domain     # trials      peak         rms
#  *    IEEE      0,30        30000       5.4e-16     1.2e-16
#  * See i0().
#  *
#  */
#
# /*                                                     i0.c            */
#
# /*
#  * Cephes Math Library Release 2.8:  June, 2000
#  * Copyright 1984, 1987, 2000 by Stephen L. Moshier
#  */
#
# /*                                                     chbevl.c
#  *
#  *     Evaluate Chebyshev series
#  *
#  *
#  *
#  * SYNOPSIS:
#  *
#  * int N;
#  * double x, y, coef[N], chebevl();
#  *
#  * y = chbevl( x, coef, N );
#  *
#  *
#  *
#  * DESCRIPTION:
#  *
#  * Evaluates the series
#  *
#  *        N-1
#  *         - '
#  *  y  =   >   coef[i] T (x/2)
#  *         -            i
#  *        i=0
#  *
#  * of Chebyshev polynomials Ti at argument x/2.
#  *
#  * Coefficients are stored in reverse order, i.e. the zero
#  * order term is last in the array.  Note N is the number of
#  * coefficients, not the order.
#  *
#  * If coefficients are for the interval a to b, x must
#  * have been transformed to x -> 2(2x - b - a)/(b-a) before
#  * entering the routine.  This maps x from (a, b) to (-1, 1),
#  * over which the Chebyshev polynomials are defined.
#  *
#  * If the coefficients are for the inverted interval, in
#  * which (a, b) is mapped to (1/b, 1/a), the transformation
#  * required is x -> 2(2ab/x - b - a)/(b-a).  If b is infinity,
#  * this becomes x -> 4a/x - 1.
#  *
#  *
#  *
#  * SPEED:
#  *
#  * Taking advantage of the recurrence properties of the
#  * Chebyshev polynomials, the routine requires one more
#  * addition per loop than evaluating a nested polynomial of
#  * the same degree.
#  *
#  */
# /*							chbevl.c	*/
#
# /*
#  * Cephes Math Library Release 2.0:  April, 1987
#  * Copyright 1985, 1987 by Stephen L. Moshier
#  * Direct inquiries to 30 Frost Street, Cambridge, MA 02140
#  */

from std.ffi import external_call
from std.math import isinf, isnan

from .core import ScalarOp

comptime _I0E_A = (
    Float64(-4.41534164647933937950E-18),
    Float64(3.33079451882223809783E-17),
    Float64(-2.43127984654795469359E-16),
    Float64(1.71539128555513303061E-15),
    Float64(-1.16853328779934516808E-14),
    Float64(7.67618549860493561688E-14),
    Float64(-4.85644678311192946090E-13),
    Float64(2.95505266312963983461E-12),
    Float64(-1.72682629144155570723E-11),
    Float64(9.67580903537323691224E-11),
    Float64(-5.18979560163526290666E-10),
    Float64(2.65982372468238665035E-9),
    Float64(-1.30002500998624804212E-8),
    Float64(6.04699502254191894932E-8),
    Float64(-2.67079385394061173391E-7),
    Float64(1.11738753912010371815E-6),
    Float64(-4.41673835845875056359E-6),
    Float64(1.64484480707288970893E-5),
    Float64(-5.75419501008210370398E-5),
    Float64(1.88502885095841655729E-4),
    Float64(-5.76375574538582365885E-4),
    Float64(1.63947561694133579842E-3),
    Float64(-4.32430999505057594430E-3),
    Float64(1.05464603945949983183E-2),
    Float64(-2.37374148058994688156E-2),
    Float64(4.93052842396707084878E-2),
    Float64(-9.49010970480476444210E-2),
    Float64(1.71620901522208775349E-1),
    Float64(-3.04682672343198398683E-1),
    Float64(6.76795274409476084995E-1),
)

comptime _I0E_B = (
    Float64(-7.23318048787475395456E-18),
    Float64(-4.83050448594418207126E-18),
    Float64(4.46562142029675999901E-17),
    Float64(3.46122286769746109310E-17),
    Float64(-2.82762398051658348494E-16),
    Float64(-3.42548561967721913462E-16),
    Float64(1.77256013305652638360E-15),
    Float64(3.81168066935262242075E-15),
    Float64(-9.55484669882830764870E-15),
    Float64(-4.15056934728722208663E-14),
    Float64(1.54008621752140982691E-14),
    Float64(3.85277838274214270114E-13),
    Float64(7.18012445138366623367E-13),
    Float64(-1.79417853150680611778E-12),
    Float64(-1.32158118404477131188E-11),
    Float64(-3.14991652796324136454E-11),
    Float64(1.18891471078464383424E-11),
    Float64(4.94060238822496958910E-10),
    Float64(3.39623202570838634515E-9),
    Float64(2.26666899049817806459E-8),
    Float64(2.04891858946906374183E-7),
    Float64(2.89137052083475648297E-6),
    Float64(6.88975834691682398426E-5),
    Float64(3.36911647825569408990E-3),
    Float64(8.04490411014108831608E-1),
)


def _i0e_chbevl[upper: Bool](x: Float64) -> Float64:
    var b0 = _I0E_B[0] if upper else _I0E_A[0]
    var b1: Float64 = 0.0
    var b2: Float64 = 0.0
    comptime for i in range(1, 25 if upper else 30):
        b2 = b1
        b1 = b0
        comptime if upper:
            b0 = x * b1 - b2 + rebind[Float64](_I0E_B[i])
        else:
            b0 = x * b1 - b2 + rebind[Float64](_I0E_A[i])
    return 0.5 * (b0 - b2)


struct I0e(ScalarOp):
    """Exponentially scaled modified Bessel I0 for real Float64 inputs."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        if isnan(x):
            return x + x  # Quiet NaNs; no payload or FP flag promise.
        if isinf(x):
            return 0.0
        if x == 0.0:
            return 1.0
        var ax = abs(x)
        if ax <= 8.0:
            return _i0e_chbevl[False](ax / 2.0 - 2.0)
        return _i0e_chbevl[True](32.0 / ax - 2.0) / external_call["sqrt", Float64](ax)

    @staticmethod
    def describe() -> String:
        return "i0e"
