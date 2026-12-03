"""Direct scaled Cephes I1e with explicit FMA; no unscaled I1 or exponential.

SciPy 1.18.0, XSF f7b85f505a94fd398024478d2e747b01dd2d7a6d,
include/xsf/cephes/i1.h and chbevl.h. C++ translation Copyright (c) 2024
SciPy. See THIRD_PARTY_NOTICES.txt for XSF and bundled Cephes BSD licenses.
"""

# /* Translated into C++ by SciPy developers in 2024.
#  * Original header with Copyright information appears below.
#  */
#
# /*                                                     i1.c
#  *
#  *     Modified Bessel function of order one
#  *
#  *
#  *
#  * SYNOPSIS:
#  *
#  * double x, y, i1();
#  *
#  * y = i1( x );
#  *
#  *
#  *
#  * DESCRIPTION:
#  *
#  * Returns modified Bessel function of order one of the
#  * argument.
#  *
#  * The function is defined as i1(x) = -i j1( ix ).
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
#  *    IEEE      0, 30       30000       1.9e-15     2.1e-16
#  *
#  *
#  */
# /*							i1e.c
#  *
#  *	Modified Bessel function of order one,
#  *	exponentially scaled
#  *
#  *
#  *
#  * SYNOPSIS:
#  *
#  * double x, y, i1e();
#  *
#  * y = i1e( x );
#  *
#  *
#  *
#  * DESCRIPTION:
#  *
#  * Returns exponentially scaled modified Bessel function
#  * of order one of the argument.
#  *
#  * The function is defined as i1(x) = -i exp(-|x|) j1( ix ).
#  *
#  *
#  *
#  * ACCURACY:
#  *
#  *                      Relative error:
#  * arithmetic   domain     # trials      peak         rms
#  *    IEEE      0, 30       30000       2.0e-15     2.0e-16
#  * See i1().
#  *
#  */
#
# /*                                                     i1.c 2          */
#
# /*
#  * Cephes Math Library Release 2.8:  June, 2000
#  * Copyright 1985, 1987, 2000 by Stephen L. Moshier
#  */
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
from std.math import fma, isinf, isnan
from .core import ScalarOp

comptime _I1E_A = (
    Float64(2.77791411276104639959E-18),
    Float64(-2.11142121435816608115E-17),
    Float64(1.55363195773620046921E-16),
    Float64(-1.10559694773538630805E-15),
    Float64(7.60068429473540693410E-15),
    Float64(-5.04218550472791168711E-14),
    Float64(3.22379336594557470981E-13),
    Float64(-1.98397439776494371520E-12),
    Float64(1.17361862988909016308E-11),
    Float64(-6.66348972350202774223E-11),
    Float64(3.62559028155211703701E-10),
    Float64(-1.88724975172282928790E-9),
    Float64(9.38153738649577178388E-9),
    Float64(-4.44505912879632808065E-8),
    Float64(2.00329475355213526229E-7),
    Float64(-8.56872026469545474066E-7),
    Float64(3.47025130813767847674E-6),
    Float64(-1.32731636560394358279E-5),
    Float64(4.78156510755005422638E-5),
    Float64(-1.61760815825896745588E-4),
    Float64(5.12285956168575772895E-4),
    Float64(-1.51357245063125314899E-3),
    Float64(4.15642294431288815669E-3),
    Float64(-1.05640848946261981558E-2),
    Float64(2.47264490306265168283E-2),
    Float64(-5.29459812080949914269E-2),
    Float64(1.02643658689847095384E-1),
    Float64(-1.76416518357834055153E-1),
    Float64(2.52587186443633654823E-1),
)

comptime _I1E_B = (
    Float64(7.51729631084210481353E-18),
    Float64(4.41434832307170791151E-18),
    Float64(-4.65030536848935832153E-17),
    Float64(-3.20952592199342395980E-17),
    Float64(2.96262899764595013876E-16),
    Float64(3.30820231092092828324E-16),
    Float64(-1.88035477551078244854E-15),
    Float64(-3.81440307243700780478E-15),
    Float64(1.04202769841288027642E-14),
    Float64(4.27244001671195135429E-14),
    Float64(-2.10154184277266431302E-14),
    Float64(-4.08355111109219731823E-13),
    Float64(-7.19855177624590851209E-13),
    Float64(2.03562854414708950722E-12),
    Float64(1.41258074366137813316E-11),
    Float64(3.25260358301548823856E-11),
    Float64(-1.89749581235054123450E-11),
    Float64(-5.58974346219658380687E-10),
    Float64(-3.83538038596423702205E-9),
    Float64(-2.63146884688951950684E-8),
    Float64(-2.51223623787020892529E-7),
    Float64(-3.88256480887769039346E-6),
    Float64(-1.10588938762623716291E-4),
    Float64(-9.76109749136146840777E-3),
    Float64(7.78576235018280120474E-1),
)


def _i1e_chbevl[upper: Bool](x: Float64) -> Float64:
    var b0 = _I1E_B[0] if upper else _I1E_A[0]
    var b1: Float64 = 0.0
    var b2: Float64 = 0.0
    comptime for i in range(1, 25 if upper else 29):
        b2 = b1
        b1 = b0
        # FMA is required by the frozen accuracy budget even with contract=off.
        comptime if upper:
            b0 = fma(x, b1, -b2) + rebind[Float64](_I1E_B[i])
        else:
            b0 = fma(x, b1, -b2) + rebind[Float64](_I1E_A[i])
    return 0.5 * (b0 - b2)


struct I1e(ScalarOp):
    """Exponentially scaled modified Bessel I1 for real Float64 inputs."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        if isnan(x):
            return x + x  # Quiet NaNs; no payload or FP flag promise.
        if x == 0.0:
            return 0.0  # Both signed inputs return positive zero.
        if isinf(x):
            return -0.0 if x < 0.0 else 0.0
        var ax = abs(x)
        var z: Float64
        if ax <= 8.0:
            z = _i1e_chbevl[False](ax / 2.0 - 2.0) * ax
        else:
            z = _i1e_chbevl[True](32.0 / ax - 2.0) / external_call["sqrt", Float64](ax)
        return -z if x < 0.0 else z

    @staticmethod
    def describe() -> String:
        return "i1e"
