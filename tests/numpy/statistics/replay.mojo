"""Generated with NumPy 2.5.5 by generate.py."""
from checks import contract, outputs, repeated

def negative_zero() raises:
    var a = repeated([0x8000000000000000], [])
    outputs("negative_zero(None, 0)", a, None, 0,
        [0x0000000000000000], [0x0000000000000000], [], [])
    outputs("negative_zero(None, 1)", a, None, 1,
        [0x7ff8000000000000], [0x7ff8000000000000], [], [])

def negative_infinity() raises:
    var a = repeated([0xfff0000000000000], [])
    outputs("negative_infinity(None, 0)", a, None, 0,
        [0x7ff8000000000000], [0x7ff8000000000000], [], [])

def signaling_nan() raises:
    var a = repeated([0x7ff0000000000023, 0x4000000000000000, 0x3ff0000000000000, 0x4010000000000000], [2, 2])
    outputs("signaling_nan(None, 0)", a, None, 0,
        [0x7ff8000000000023], [0x7ff8000000000023], [], [1, 1])
    outputs("signaling_nan(0, -1)", a, 0, -1,
        [0x7ff8000000000023, 0x3fe5555555555555], [0x7ff8000000000023, 0x3fea20bd700c2c3e], [2], [1, 2])
    outputs("signaling_nan(1, 1)", a, 1, 1,
        [0x7ff8000000000023, 0x4012000000000000], [0x7ff8000000000023, 0x4000f876ccdf6cd9], [2], [2, 1])

def empty() raises:
    var a = repeated([], [2, 0, 3])
    outputs("empty(None, 0)", a, None, 0,
        [0x7ff8000000000000], [0x7ff8000000000000], [], [1, 1, 1])
    outputs("empty(1, 0)", a, 1, 0,
        [0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000], [0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000], [2, 3], [2, 1, 3])
    outputs("empty(1, -1)", a, 1, -1,
        [0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000], [0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000], [2, 3], [2, 1, 3])
    outputs("empty(1, -9223372036854775808)", a, 1, Int.MIN,
        [0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000], [0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000], [2, 3], [2, 1, 3])
    outputs("empty(-1, 0)", a, -1, 0,
        [], [], [2, 0], [2, 0, 1])

def near_constant() raises:
    var a = repeated([0x3ff0000000000000, 0x3ff0000000000001, 0x3feffffffffffffe, 0x3ff0000000000002], [2, 3, 5])
    outputs("near_constant(None, 0)", a, None, 0,
        [0x3976eeeeeeeeeeef], [0x3cb327cf1c206226], [], [1, 1, 1])
    outputs("near_constant(-2, 1)", a, -2, 1,
        [0x3970000000000000, 0x3984000000000000, 0x3984000000000000, 0x3970000000000000, 0x3970000000000000, 0x3970000000000000, 0x3970000000000000, 0x3984000000000000, 0x3984000000000000, 0x3970000000000000], [0x3cb0000000000000, 0x3cb94c583ada5b53, 0x3cb94c583ada5b53, 0x3cb0000000000000, 0x3cb0000000000000, 0x3cb0000000000000, 0x3cb0000000000000, 0x3cb94c583ada5b53, 0x3cb94c583ada5b53, 0x3cb0000000000000], [2, 5], [2, 1, 5])
    outputs("near_constant(0, -2)", a, 0, -2,
        [0x3960000000000000, 0x3950000000000000, 0x3960000000000000, 0x3974000000000000, 0x3960000000000000, 0x3950000000000000, 0x3960000000000000, 0x3974000000000000, 0x3960000000000000, 0x3950000000000000, 0x3960000000000000, 0x3974000000000000, 0x3960000000000000, 0x3950000000000000, 0x3960000000000000], [0x3ca6a09e667f3bcd, 0x3ca0000000000000, 0x3ca6a09e667f3bcd, 0x3cb1e3779b97f4a8, 0x3ca6a09e667f3bcd, 0x3ca0000000000000, 0x3ca6a09e667f3bcd, 0x3cb1e3779b97f4a8, 0x3ca6a09e667f3bcd, 0x3ca0000000000000, 0x3ca6a09e667f3bcd, 0x3cb1e3779b97f4a8, 0x3ca6a09e667f3bcd, 0x3ca0000000000000, 0x3ca6a09e667f3bcd], [3, 5], [1, 3, 5])
    outputs("near_constant(2, 0)", a, 2, 0,
        [0x3973333333333333, 0x3976666666666666, 0x3976666666666666, 0x3986666666666666, 0x3973333333333333, 0x3976666666666666], [0x3cb186f174f88472, 0x3cb2ee73dadc9b57, 0x3cb2ee73dadc9b57, 0x3cbac5eb3f7ab2f8, 0x3cb186f174f88472, 0x3cb2ee73dadc9b57], [2, 3], [2, 3, 1])

def overflowing_mean() raises:
    var a = repeated([0x7fefffffffffffff], [2])
    outputs("overflowing_mean(None, 0)", a, None, 0,
        [0x7ff0000000000000], [0x7ff0000000000000], [], [1])
    outputs("overflowing_mean(0, 3)", a, 0, 3,
        [0x7ff0000000000000], [0x7ff0000000000000], [], [1])

def overflowing_square() raises:
    var a = repeated([0xffe1ccf385ebc8a0, 0x7fe1ccf385ebc8a0], [2])
    outputs("overflowing_square(0, 0)", a, 0, 0,
        [0x7ff0000000000000], [0x7ff0000000000000], [], [1])

def subnormal() raises:
    var a = repeated([0x0000000000000000, 0x1e80000000000000, 0x9e80000000000000, 0x0000000000000001], [4])
    outputs("subnormal(0, 0)", a, 0, 0,
        [0x0000000000000008], [0x1e76a09e667f3bcd], [], [1])

def degrees() raises:
    var a = repeated([0x4000000000000000, 0x4010000000000000], [2])
    outputs("degrees(0, 1)", a, 0, 1,
        [0x4000000000000000], [0x3ff6a09e667f3bcd], [], [1])
    outputs("degrees(0, 2)", a, 0, 2,
        [0x7ff0000000000000], [0x7ff0000000000000], [], [1])
    outputs("degrees(0, 7)", a, 0, 7,
        [0x7ff0000000000000], [0x7ff0000000000000], [], [1])
    outputs("degrees(0, -2)", a, 0, -2,
        [0x3fe0000000000000], [0x3fe6a09e667f3bcd], [], [1])
    outputs("degrees(0, -9223372036854775808)", a, 0, Int.MIN,
        [0x7ff0000000000000], [0x7ff0000000000000], [], [1])
    outputs("degrees(0, -9223372036854775805)", a, 0, -9223372036854775805,
        [0x3c10000000000000], [0x3e00000000000000], [], [1])
    outputs("degrees(0, 9223372036854775807)", a, 0, Int.MAX,
        [0x7ff0000000000000], [0x7ff0000000000000], [], [1])

def constant() raises:
    var a = repeated([0x4008000000000000], [2])
    outputs("constant(0, 3)", a, 0, 3,
        [0x7ff8000000000000], [0x7ff8000000000000], [], [1])

def strided() raises:
    var a = repeated([0xbff2147ae147ae14, 0x3fd5555555555555, 0x3ff004189374bc6a, 0x4003333333333333, 0xbfc0000000000000, 0x401c47ae147ae148, 0xc001d70a3d70a3d7], [257, 2])
    outputs("strided(0, 1)", a, 0, 1,
        [0x401f783b87fc5561, 0x401fe0e1d8107866], [0x4006706acaf2498d, 0x4006959b425aea53], [2], [1, 2])

def contiguous() raises:
    var a = repeated([0xbff2147ae147ae14, 0x3fd5555555555555, 0x3ff004189374bc6a, 0x4003333333333333, 0xbfc0000000000000, 0x401c47ae147ae148, 0xc001d70a3d70a3d7], [2, 257])
    outputs("contiguous(-1, 1)", a, -1, 1,
        [0x401f55618af2a061, 0x40200262a62d36a2], [0x400663fa7a2c344b, 0x4006a24e21b533fe], [2], [2, 1])

def long_axis() raises:
    var a = repeated([0xbff2147ae147ae14, 0x3fd5555555555555, 0x3ff004189374bc6a, 0x4003333333333333, 0xbfc0000000000000, 0x401c47ae147ae148, 0xc001d70a3d70a3d7], [1, 16433, 1])
    outputs("long_axis(1, 0)", a, 1, 0,
        [0x401fb0f6cbb4234f], [0x4006849b8b62f4ca], [1, 1], [1, 1, 1])
    outputs("long_axis(None, 0)", a, None, 0,
        [0x401fb0f6cbb4234f], [0x4006849b8b62f4ca], [], [1, 1, 1])

def main() raises:
    contract()
    negative_zero()
    negative_infinity()
    signaling_nan()
    empty()
    near_constant()
    overflowing_mean()
    overflowing_square()
    subnormal()
    degrees()
    constant()
    strided()
    contiguous()
    long_axis()
