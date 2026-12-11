"""Generated with NumPy 2.5.5 by generate.py. Inputs repeat in C order."""
from std.testing import assert_raises
import mojj as jj
from check_reduction import contract, outputs, repeated

def scalar() raises:
    var y = repeated([0x8000000000000000], [])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0x0000000000000000], [], [],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0x0000000000000000], [], [],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0x8000000000000000], [], [],
    )
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, -2)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, -2, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.sum axis _2"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, -2)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, -2, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.mean axis _2"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, -2)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, -2, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.prod axis _2"].monad(y)
    outputs["numpy.sum axis _1"](
        y, jj.numpy_sum(y, -1), jj.numpy_sum(y, -1, keepdims=True),
        [0x0000000000000000], [], [],
    )
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, -1)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, -1, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.mean axis _1"].monad(y)
    outputs["numpy.prod axis _1"](
        y, jj.numpy_prod(y, -1), jj.numpy_prod(y, -1, keepdims=True),
        [0x8000000000000000], [], [],
    )
    outputs["numpy.sum axis 0"](
        y, jj.numpy_sum(y, 0), jj.numpy_sum(y, 0, keepdims=True),
        [0x0000000000000000], [], [],
    )
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, 0)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, 0, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.mean axis 0"].monad(y)
    outputs["numpy.prod axis 0"](
        y, jj.numpy_prod(y, 0), jj.numpy_prod(y, 0, keepdims=True),
        [0x8000000000000000], [], [],
    )
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, 1)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, 1, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.sum axis 1"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, 1)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, 1, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.mean axis 1"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, 1)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, 1, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.prod axis 1"].monad(y)

def empty_vector() raises:
    var y = repeated([], [0])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0x0000000000000000], [], [1],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0x7ff8000000000000], [], [1],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0x3ff0000000000000], [], [1],
    )
    outputs["numpy.sum axis _1"](
        y, jj.numpy_sum(y, -1), jj.numpy_sum(y, -1, keepdims=True),
        [0x0000000000000000], [], [1],
    )
    outputs["numpy.mean axis _1"](
        y, jj.numpy_mean(y, -1), jj.numpy_mean(y, -1, keepdims=True),
        [0x7ff8000000000000], [], [1],
    )
    outputs["numpy.prod axis _1"](
        y, jj.numpy_prod(y, -1), jj.numpy_prod(y, -1, keepdims=True),
        [0x3ff0000000000000], [], [1],
    )
    outputs["numpy.sum axis 0"](
        y, jj.numpy_sum(y, 0), jj.numpy_sum(y, 0, keepdims=True),
        [0x0000000000000000], [], [1],
    )
    outputs["numpy.mean axis 0"](
        y, jj.numpy_mean(y, 0), jj.numpy_mean(y, 0, keepdims=True),
        [0x7ff8000000000000], [], [1],
    )
    outputs["numpy.prod axis 0"](
        y, jj.numpy_prod(y, 0), jj.numpy_prod(y, 0, keepdims=True),
        [0x3ff0000000000000], [], [1],
    )
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, 1)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, 1, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.sum axis 1"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, 1)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, 1, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.mean axis 1"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, 1)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, 1, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.prod axis 1"].monad(y)

def empty_interior() raises:
    var y = repeated([], [2, 0, 3])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0x0000000000000000], [], [1, 1, 1],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0x7ff8000000000000], [], [1, 1, 1],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0x3ff0000000000000], [], [1, 1, 1],
    )
    outputs["numpy.sum axis _3"](
        y, jj.numpy_sum(y, -3), jj.numpy_sum(y, -3, keepdims=True),
        [], [0, 3], [1, 0, 3],
    )
    outputs["numpy.mean axis _3"](
        y, jj.numpy_mean(y, -3), jj.numpy_mean(y, -3, keepdims=True),
        [], [0, 3], [1, 0, 3],
    )
    outputs["numpy.prod axis _3"](
        y, jj.numpy_prod(y, -3), jj.numpy_prod(y, -3, keepdims=True),
        [], [0, 3], [1, 0, 3],
    )
    outputs["numpy.sum axis 1"](
        y, jj.numpy_sum(y, 1), jj.numpy_sum(y, 1, keepdims=True),
        [0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000], [2, 3], [2, 1, 3],
    )
    outputs["numpy.mean axis 1"](
        y, jj.numpy_mean(y, 1), jj.numpy_mean(y, 1, keepdims=True),
        [0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000], [2, 3], [2, 1, 3],
    )
    outputs["numpy.prod axis 1"](
        y, jj.numpy_prod(y, 1), jj.numpy_prod(y, 1, keepdims=True),
        [0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000], [2, 3], [2, 1, 3],
    )
    outputs["numpy.sum axis _1"](
        y, jj.numpy_sum(y, -1), jj.numpy_sum(y, -1, keepdims=True),
        [], [2, 0], [2, 0, 1],
    )
    outputs["numpy.mean axis _1"](
        y, jj.numpy_mean(y, -1), jj.numpy_mean(y, -1, keepdims=True),
        [], [2, 0], [2, 0, 1],
    )
    outputs["numpy.prod axis _1"](
        y, jj.numpy_prod(y, -1), jj.numpy_prod(y, -1, keepdims=True),
        [], [2, 0], [2, 0, 1],
    )
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, 3)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, 3, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.sum axis 3"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, 3)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, 3, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.mean axis 3"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, 3)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, 3, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.prod axis 3"].monad(y)

def cube() raises:
    var y = repeated([0x4000000000000000, 0xc008000000000000, 0x401c000000000000, 0x3ff0000000000000, 0x3fe0000000000000], [2, 3, 2])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0x402c000000000000], [], [1, 1, 1],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0x3ff2aaaaaaaaaaab], [], [1, 1, 1],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0xc0a4ac0000000000], [], [1, 1, 1],
    )
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, -4)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, -4, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.sum axis _4"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, -4)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, -4, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.mean axis _4"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, -4)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, -4, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.prod axis _4"].monad(y)
    outputs["numpy.sum axis _3"](
        y, jj.numpy_sum(y, -3), jj.numpy_sum(y, -3, keepdims=True),
        [0xbff0000000000000, 0x4010000000000000, 0x4020000000000000, 0x3ff8000000000000, 0x4004000000000000, 0xbff0000000000000], [3, 2], [1, 3, 2],
    )
    outputs["numpy.mean axis _3"](
        y, jj.numpy_mean(y, -3), jj.numpy_mean(y, -3, keepdims=True),
        [0xbfe0000000000000, 0x4000000000000000, 0x4010000000000000, 0x3fe8000000000000, 0x3ff4000000000000, 0xbfe0000000000000], [3, 2], [1, 3, 2],
    )
    outputs["numpy.prod axis _3"](
        y, jj.numpy_prod(y, -3), jj.numpy_prod(y, -3, keepdims=True),
        [0xc018000000000000, 0xc035000000000000, 0x401c000000000000, 0x3fe0000000000000, 0x3ff0000000000000, 0xc018000000000000], [3, 2], [1, 3, 2],
    )
    outputs["numpy.sum axis _2"](
        y, jj.numpy_sum(y, -2), jj.numpy_sum(y, -2, keepdims=True),
        [0x4023000000000000, 0x0000000000000000, 0x0000000000000000, 0x4012000000000000], [2, 2], [2, 1, 2],
    )
    outputs["numpy.mean axis _2"](
        y, jj.numpy_mean(y, -2), jj.numpy_mean(y, -2, keepdims=True),
        [0x4009555555555555, 0x0000000000000000, 0x0000000000000000, 0x3ff8000000000000], [2, 2], [2, 1, 2],
    )
    outputs["numpy.prod axis _2"](
        y, jj.numpy_prod(y, -2), jj.numpy_prod(y, -2, keepdims=True),
        [0x401c000000000000, 0xc018000000000000, 0xc018000000000000, 0xc025000000000000], [2, 2], [2, 1, 2],
    )
    outputs["numpy.sum axis _1"](
        y, jj.numpy_sum(y, -1), jj.numpy_sum(y, -1, keepdims=True),
        [0xbff0000000000000, 0x4020000000000000, 0x4004000000000000, 0x4010000000000000, 0x3ff8000000000000, 0xbff0000000000000], [2, 3], [2, 3, 1],
    )
    outputs["numpy.mean axis _1"](
        y, jj.numpy_mean(y, -1), jj.numpy_mean(y, -1, keepdims=True),
        [0xbfe0000000000000, 0x4010000000000000, 0x3ff4000000000000, 0x4000000000000000, 0x3fe8000000000000, 0xbfe0000000000000], [2, 3], [2, 3, 1],
    )
    outputs["numpy.prod axis _1"](
        y, jj.numpy_prod(y, -1), jj.numpy_prod(y, -1, keepdims=True),
        [0xc018000000000000, 0x401c000000000000, 0x3ff0000000000000, 0xc035000000000000, 0x3fe0000000000000, 0xc018000000000000], [2, 3], [2, 3, 1],
    )
    outputs["numpy.sum axis 0"](
        y, jj.numpy_sum(y, 0), jj.numpy_sum(y, 0, keepdims=True),
        [0xbff0000000000000, 0x4010000000000000, 0x4020000000000000, 0x3ff8000000000000, 0x4004000000000000, 0xbff0000000000000], [3, 2], [1, 3, 2],
    )
    outputs["numpy.mean axis 0"](
        y, jj.numpy_mean(y, 0), jj.numpy_mean(y, 0, keepdims=True),
        [0xbfe0000000000000, 0x4000000000000000, 0x4010000000000000, 0x3fe8000000000000, 0x3ff4000000000000, 0xbfe0000000000000], [3, 2], [1, 3, 2],
    )
    outputs["numpy.prod axis 0"](
        y, jj.numpy_prod(y, 0), jj.numpy_prod(y, 0, keepdims=True),
        [0xc018000000000000, 0xc035000000000000, 0x401c000000000000, 0x3fe0000000000000, 0x3ff0000000000000, 0xc018000000000000], [3, 2], [1, 3, 2],
    )
    outputs["numpy.sum axis 1"](
        y, jj.numpy_sum(y, 1), jj.numpy_sum(y, 1, keepdims=True),
        [0x4023000000000000, 0x0000000000000000, 0x0000000000000000, 0x4012000000000000], [2, 2], [2, 1, 2],
    )
    outputs["numpy.mean axis 1"](
        y, jj.numpy_mean(y, 1), jj.numpy_mean(y, 1, keepdims=True),
        [0x4009555555555555, 0x0000000000000000, 0x0000000000000000, 0x3ff8000000000000], [2, 2], [2, 1, 2],
    )
    outputs["numpy.prod axis 1"](
        y, jj.numpy_prod(y, 1), jj.numpy_prod(y, 1, keepdims=True),
        [0x401c000000000000, 0xc018000000000000, 0xc018000000000000, 0xc025000000000000], [2, 2], [2, 1, 2],
    )
    outputs["numpy.sum axis 2"](
        y, jj.numpy_sum(y, 2), jj.numpy_sum(y, 2, keepdims=True),
        [0xbff0000000000000, 0x4020000000000000, 0x4004000000000000, 0x4010000000000000, 0x3ff8000000000000, 0xbff0000000000000], [2, 3], [2, 3, 1],
    )
    outputs["numpy.mean axis 2"](
        y, jj.numpy_mean(y, 2), jj.numpy_mean(y, 2, keepdims=True),
        [0xbfe0000000000000, 0x4010000000000000, 0x3ff4000000000000, 0x4000000000000000, 0x3fe8000000000000, 0xbfe0000000000000], [2, 3], [2, 3, 1],
    )
    outputs["numpy.prod axis 2"](
        y, jj.numpy_prod(y, 2), jj.numpy_prod(y, 2, keepdims=True),
        [0xc018000000000000, 0x401c000000000000, 0x3ff0000000000000, 0xc035000000000000, 0x3fe0000000000000, 0xc018000000000000], [2, 3], [2, 3, 1],
    )
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, 3)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, 3, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.sum axis 3"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, 3)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(y, 3, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.mean axis 3"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, 3)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_prod(y, 3, keepdims=True)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy.prod axis 3"].monad(y)

def singleton_axes() raises:
    var y = repeated([0x4341c37937e08000, 0x3ff0000000000000, 0xc341c37937e08000, 0x3ff0000000000000, 0x4008000000000000, 0xc000000000000000, 0x3fc0000000000000], [1, 33, 1])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0x4026000000000000], [], [1, 1, 1],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0x3fd5555555555555], [], [1, 1, 1],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0xe1259aef5f894cee], [], [1, 1, 1],
    )
    outputs["numpy.sum axis 1"](
        y, jj.numpy_sum(y, 1), jj.numpy_sum(y, 1, keepdims=True),
        [0x4026000000000000], [1, 1], [1, 1, 1],
    )
    outputs["numpy.mean axis 1"](
        y, jj.numpy_mean(y, 1), jj.numpy_mean(y, 1, keepdims=True),
        [0x3fd5555555555555], [1, 1], [1, 1, 1],
    )
    outputs["numpy.prod axis 1"](
        y, jj.numpy_prod(y, 1), jj.numpy_prod(y, 1, keepdims=True),
        [0xe1259aef5f894cee], [1, 1], [1, 1, 1],
    )

def negative_zero() raises:
    var y = repeated([0x8000000000000000, 0x8000000000000000, 0x8000000000000000, 0x3ff0000000000000, 0x0000000000000000, 0xc000000000000000], [2, 3])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0xbff0000000000000], [], [1, 1],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0xbfc5555555555555], [], [1, 1],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0x0000000000000000], [], [1, 1],
    )
    outputs["numpy.sum axis 0"](
        y, jj.numpy_sum(y, 0), jj.numpy_sum(y, 0, keepdims=True),
        [0x3ff0000000000000, 0x0000000000000000, 0xc000000000000000], [3], [1, 3],
    )
    outputs["numpy.mean axis 0"](
        y, jj.numpy_mean(y, 0), jj.numpy_mean(y, 0, keepdims=True),
        [0x3fe0000000000000, 0x0000000000000000, 0xbff0000000000000], [3], [1, 3],
    )
    outputs["numpy.prod axis 0"](
        y, jj.numpy_prod(y, 0), jj.numpy_prod(y, 0, keepdims=True),
        [0x8000000000000000, 0x8000000000000000, 0x0000000000000000], [3], [1, 3],
    )
    outputs["numpy.sum axis 1"](
        y, jj.numpy_sum(y, 1), jj.numpy_sum(y, 1, keepdims=True),
        [0x0000000000000000, 0xbff0000000000000], [2], [2, 1],
    )
    outputs["numpy.mean axis 1"](
        y, jj.numpy_mean(y, 1), jj.numpy_mean(y, 1, keepdims=True),
        [0x0000000000000000, 0xbfd5555555555555], [2], [2, 1],
    )
    outputs["numpy.prod axis 1"](
        y, jj.numpy_prod(y, 1), jj.numpy_prod(y, 1, keepdims=True),
        [0x8000000000000000, 0x8000000000000000], [2], [2, 1],
    )

def special() raises:
    var y = repeated([0x7ff0000000000000, 0xfff0000000000000, 0x0000000000000001, 0x3fe0000000000000, 0xffe1ccf385ebc8a0, 0x4000000000000000, 0x7ff8000000000000, 0x8000000000000000], [2, 4])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0x7ff8000000000000], [], [1, 1],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0x7ff8000000000000], [], [1, 1],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0x7ff8000000000000], [], [1, 1],
    )
    outputs["numpy.sum axis 0"](
        y, jj.numpy_sum(y, 0), jj.numpy_sum(y, 0, keepdims=True),
        [0x7ff0000000000000, 0xfff0000000000000, 0x7ff8000000000000, 0x3fe0000000000000], [4], [1, 4],
    )
    outputs["numpy.mean axis 0"](
        y, jj.numpy_mean(y, 0), jj.numpy_mean(y, 0, keepdims=True),
        [0x7ff0000000000000, 0xfff0000000000000, 0x7ff8000000000000, 0x3fd0000000000000], [4], [1, 4],
    )
    outputs["numpy.prod axis 0"](
        y, jj.numpy_prod(y, 0), jj.numpy_prod(y, 0, keepdims=True),
        [0xfff0000000000000, 0xfff0000000000000, 0x7ff8000000000000, 0x8000000000000000], [4], [1, 4],
    )
    outputs["numpy.sum axis 1"](
        y, jj.numpy_sum(y, 1), jj.numpy_sum(y, 1, keepdims=True),
        [0x7ff8000000000000, 0x7ff8000000000000], [2], [2, 1],
    )
    outputs["numpy.mean axis 1"](
        y, jj.numpy_mean(y, 1), jj.numpy_mean(y, 1, keepdims=True),
        [0x7ff8000000000000, 0x7ff8000000000000], [2], [2, 1],
    )
    outputs["numpy.prod axis 1"](
        y, jj.numpy_prod(y, 1), jj.numpy_prod(y, 1, keepdims=True),
        [0xfff0000000000000, 0x7ff8000000000000], [2], [2, 1],
    )

def contiguous_rounding() raises:
    var y = repeated([0x3ff0000000000001, 0x3feffffffffffc00, 0xbff004189374bc6a, 0xbfeff7ced916872b, 0x3ff028f5c28f5c29, 0x3fefaee41e6a7498], [2, 257])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0x40654044f14c8a93], [], [1, 1],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0x3fd52b19d775157e], [], [1, 1],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0x3fefff4ba70efbfe], [], [1, 1],
    )
    outputs["numpy.sum axis 1"](
        y, jj.numpy_sum(y, 1), jj.numpy_sum(y, 1, keepdims=True),
        [0x405540e7f8b33ed6, 0x40553fa1e9e5d64f], [2], [2, 1],
    )
    outputs["numpy.mean axis 1"](
        y, jj.numpy_mean(y, 1), jj.numpy_mean(y, 1, keepdims=True),
        [0x3fd52bbc3c76c80e, 0x3fd52a77727362ec], [2], [2, 1],
    )
    outputs["numpy.prod axis 1"](
        y, jj.numpy_prod(y, 1), jj.numpy_prod(y, 1, keepdims=True),
        [0x3ff028c838a6d1df, 0x3fefae8ad6034842], [2], [2, 1],
    )

def strided_rounding() raises:
    var y = repeated([0x3ff0000000000001, 0x3feffffffffffc00, 0xbff004189374bc6a, 0xbfeff7ced916872b, 0x3ff028f5c28f5c29, 0x3fefaee41e6a7498], [257, 2])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0x40654044f14c8a93], [], [1, 1],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0x3fd52b19d775157e], [], [1, 1],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0x3fefff4ba70efbfe], [], [1, 1],
    )
    outputs["numpy.sum axis 0"](
        y, jj.numpy_sum(y, 0), jj.numpy_sum(y, 0, keepdims=True),
        [0x405570e560418939, 0x40550fa482578be7], [2], [1, 2],
    )
    outputs["numpy.mean axis 0"](
        y, jj.numpy_mean(y, 0), jj.numpy_mean(y, 0, keepdims=True),
        [0x3fd55b89d66b1e1b, 0x3fd4faa9d87f0cda], [2], [1, 2],
    )
    outputs["numpy.prod axis 0"](
        y, jj.numpy_prod(y, 0), jj.numpy_prod(y, 0, keepdims=True),
        [0x40044fb070b244c2, 0x3fd9349b2a2f0cc6], [2], [1, 2],
    )

def contiguous_pairwise() raises:
    var y = repeated([0x4341c37937e08000, 0x3ff0000000000000, 0xc341c37937e08000, 0x3ff0000000000000, 0x4008000000000000, 0xc000000000000000, 0x3fc0000000000000], [3, 8247])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0x40c8fe0000000000], [], [1, 1],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0x3fe08ce32edcc9da], [], [1, 1],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0xfff0000000000000], [], [1, 1],
    )
    outputs["numpy.sum axis 1"](
        y, jj.numpy_sum(y, 1), jj.numpy_sum(y, 1, keepdims=True),
        [0x4341c37937e08879, 0x40b0fa0000000000, 0xc341c37937e07788], [3], [3, 1],
    )
    outputs["numpy.mean axis 1"](
        y, jj.numpy_mean(y, 1), jj.numpy_mean(y, 1, keepdims=True),
        [0x4271a5255fa42657, 0x3fe0dd0420e77234, 0xc271a5255fa41583], [3], [3, 1],
    )
    outputs["numpy.prod axis 1"](
        y, jj.numpy_prod(y, 1), jj.numpy_prod(y, 1, keepdims=True),
        [0x7ff0000000000000, 0x7ff0000000000000, 0xfff0000000000000], [3], [3, 1],
    )

def strided_pairwise() raises:
    var y = repeated([0x4341c37937e08000, 0x3ff0000000000000, 0xc341c37937e08000, 0x3ff0000000000000, 0x4008000000000000, 0xc000000000000000, 0x3fc0000000000000], [8247, 3])
    outputs["numpy.sum"](
        y, jj.numpy_sum(y), jj.numpy_sum(y, keepdims=True),
        [0x40c8fe0000000000], [], [1, 1],
    )
    outputs["numpy.mean"](
        y, jj.numpy_mean(y), jj.numpy_mean(y, keepdims=True),
        [0x3fe08ce32edcc9da], [], [1, 1],
    )
    outputs["numpy.prod"](
        y, jj.numpy_prod(y), jj.numpy_prod(y, keepdims=True),
        [0xfff0000000000000], [], [1, 1],
    )
    outputs["numpy.sum axis 0"](
        y, jj.numpy_sum(y, 0), jj.numpy_sum(y, 0, keepdims=True),
        [0x4341c37937e08933, 0x40b2670000000000, 0xc341c37937e076cb], [3], [1, 3],
    )
    outputs["numpy.mean axis 0"](
        y, jj.numpy_mean(y, 0), jj.numpy_mean(y, 0, keepdims=True),
        [0x4271a5255fa42710, 0x3fe24794f7f5d180, 0xc271a5255fa414c7], [3], [1, 3],
    )
    outputs["numpy.prod axis 0"](
        y, jj.numpy_prod(y, 0), jj.numpy_prod(y, 0, keepdims=True),
        [0x7ff0000000000000, 0x7ff0000000000000, 0xfff0000000000000], [3], [1, 3],
    )

def main() raises:
    scalar()
    empty_vector()
    empty_interior()
    cube()
    singleton_axes()
    negative_zero()
    special()
    contiguous_rounding()
    strided_rounding()
    contiguous_pairwise()
    strided_pairwise()
    contract()
