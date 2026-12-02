"""Generated with NumPy 2.5.5 by generate.py."""
from std.collections import List
from _checks import check, noun
from mojj.numpy_signal import NumpySignalMode, numpy_convolve, numpy_correlate


def oracle() raises:
    # even kernel
    var a0 = noun([0x401c000000000000, 0x4000000000000000, 0xc010000000000000, 0x4008000000000000, 0x3ff0000000000000], [5])
    var v0 = noun([0x4000000000000000, 0xc008000000000000], [2])
    check("even kernel convolve full",
        numpy_convolve(a0, v0, NumpySignalMode.FULL),
        noun([0x402c000000000000, 0xc031000000000000, 0xc02c000000000000, 0x4032000000000000, 0xc01c000000000000, 0xc008000000000000], [6]), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
    check("even kernel convolve same",
        numpy_convolve(a0, v0, NumpySignalMode.SAME),
        noun([0x402c000000000000, 0xc031000000000000, 0xc02c000000000000, 0x4032000000000000, 0xc01c000000000000], [5]), [0.0, 0.0, 0.0, 0.0, 0.0])
    check("even kernel convolve valid",
        numpy_convolve(a0, v0, NumpySignalMode.VALID),
        noun([0xc031000000000000, 0xc02c000000000000, 0x4032000000000000, 0xc01c000000000000], [4]), [0.0, 0.0, 0.0, 0.0])
    check("even kernel correlate full",
        numpy_correlate(a0, v0, NumpySignalMode.FULL),
        noun([0xc035000000000000, 0x4020000000000000, 0x4030000000000000, 0xc031000000000000, 0x4008000000000000, 0x4000000000000000], [6]), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
    check("even kernel correlate same",
        numpy_correlate(a0, v0, NumpySignalMode.SAME),
        noun([0xc035000000000000, 0x4020000000000000, 0x4030000000000000, 0xc031000000000000, 0x4008000000000000], [5]), [0.0, 0.0, 0.0, 0.0, 0.0])
    check("even kernel correlate valid",
        numpy_correlate(a0, v0, NumpySignalMode.VALID),
        noun([0x4020000000000000, 0x4030000000000000, 0xc031000000000000, 0x4008000000000000], [4]), [0.0, 0.0, 0.0, 0.0])
    # even first operand
    var a1 = noun([0x4000000000000000, 0xc008000000000000], [2])
    var v1 = noun([0x401c000000000000, 0x4000000000000000, 0xc010000000000000, 0x4008000000000000, 0x3ff0000000000000], [5])
    check("even first operand convolve full",
        numpy_convolve(a1, v1, NumpySignalMode.FULL),
        noun([0x402c000000000000, 0xc031000000000000, 0xc02c000000000000, 0x4032000000000000, 0xc01c000000000000, 0xc008000000000000], [6]), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
    check("even first operand convolve same",
        numpy_convolve(a1, v1, NumpySignalMode.SAME),
        noun([0x402c000000000000, 0xc031000000000000, 0xc02c000000000000, 0x4032000000000000, 0xc01c000000000000], [5]), [0.0, 0.0, 0.0, 0.0, 0.0])
    check("even first operand convolve valid",
        numpy_convolve(a1, v1, NumpySignalMode.VALID),
        noun([0xc031000000000000, 0xc02c000000000000, 0x4032000000000000, 0xc01c000000000000], [4]), [0.0, 0.0, 0.0, 0.0])
    check("even first operand correlate full",
        numpy_correlate(a1, v1, NumpySignalMode.FULL),
        noun([0x4000000000000000, 0x4008000000000000, 0xc031000000000000, 0x4030000000000000, 0x4020000000000000, 0xc035000000000000], [6]), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
    check("even first operand correlate same",
        numpy_correlate(a1, v1, NumpySignalMode.SAME),
        noun([0x4008000000000000, 0xc031000000000000, 0x4030000000000000, 0x4020000000000000, 0xc035000000000000], [5]), [0.0, 0.0, 0.0, 0.0, 0.0])
    check("even first operand correlate valid",
        numpy_correlate(a1, v1, NumpySignalMode.VALID),
        noun([0x4008000000000000, 0xc031000000000000, 0x4030000000000000, 0x4020000000000000], [4]), [0.0, 0.0, 0.0, 0.0])
    # equal even lengths
    var a2 = noun([0x3ff0000000000000, 0x4000000000000000, 0x401c000000000000, 0xc010000000000000], [4])
    var v2 = noun([0x4008000000000000, 0x4000000000000000, 0x0000000000000000, 0x4014000000000000], [4])
    check("equal even lengths convolve full",
        numpy_convolve(a2, v2, NumpySignalMode.FULL),
        noun([0x4008000000000000, 0x4020000000000000, 0x4039000000000000, 0x401c000000000000, 0x4000000000000000, 0x4041800000000000, 0xc034000000000000], [7]), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
    check("equal even lengths convolve same",
        numpy_convolve(a2, v2, NumpySignalMode.SAME),
        noun([0x4020000000000000, 0x4039000000000000, 0x401c000000000000, 0x4000000000000000], [4]), [0.0, 0.0, 0.0, 0.0])
    check("equal even lengths convolve valid",
        numpy_convolve(a2, v2, NumpySignalMode.VALID),
        noun([0x401c000000000000], [1]), [0.0])
    check("equal even lengths correlate full",
        numpy_correlate(a2, v2, NumpySignalMode.FULL),
        noun([0x4014000000000000, 0x4024000000000000, 0x4042800000000000, 0xc02a000000000000, 0x4034000000000000, 0x402a000000000000, 0xc028000000000000], [7]), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
    check("equal even lengths correlate same",
        numpy_correlate(a2, v2, NumpySignalMode.SAME),
        noun([0x4024000000000000, 0x4042800000000000, 0xc02a000000000000, 0x4034000000000000], [4]), [0.0, 0.0, 0.0, 0.0])
    check("equal even lengths correlate valid",
        numpy_correlate(a2, v2, NumpySignalMode.VALID),
        noun([0xc02a000000000000], [1]), [0.0])
    # unequal odd lengths
    var a3 = noun([0x4008000000000000, 0x3ff0000000000000, 0x0000000000000000], [3])
    var v3 = noun([0x4000000000000000, 0x4010000000000000, 0x401c000000000000, 0xc000000000000000, 0x3ff0000000000000], [5])
    check("unequal odd lengths convolve full",
        numpy_convolve(a3, v3, NumpySignalMode.FULL),
        noun([0x4018000000000000, 0x402c000000000000, 0x4039000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x0000000000000000], [7]), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
    check("unequal odd lengths convolve same",
        numpy_convolve(a3, v3, NumpySignalMode.SAME),
        noun([0x402c000000000000, 0x4039000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000], [5]), [0.0, 0.0, 0.0, 0.0, 0.0])
    check("unequal odd lengths convolve valid",
        numpy_convolve(a3, v3, NumpySignalMode.VALID),
        noun([0x4039000000000000, 0x3ff0000000000000, 0x3ff0000000000000], [3]), [0.0, 0.0, 0.0])
    check("unequal odd lengths correlate full",
        numpy_correlate(a3, v3, NumpySignalMode.FULL),
        noun([0x4008000000000000, 0xc014000000000000, 0x4033000000000000, 0x4033000000000000, 0x4024000000000000, 0x4000000000000000, 0x0000000000000000], [7]), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
    check("unequal odd lengths correlate same",
        numpy_correlate(a3, v3, NumpySignalMode.SAME),
        noun([0xc014000000000000, 0x4033000000000000, 0x4033000000000000, 0x4024000000000000, 0x4000000000000000], [5]), [0.0, 0.0, 0.0, 0.0, 0.0])
    check("unequal odd lengths correlate valid",
        numpy_correlate(a3, v3, NumpySignalMode.VALID),
        noun([0x4033000000000000, 0x4033000000000000, 0x4024000000000000], [3]), [0.0, 0.0, 0.0])
    # singleton
    var a4 = noun([0xc000000000000000], [1])
    var v4 = noun([0x8000000000000000], [1])
    check("singleton convolve full",
        numpy_convolve(a4, v4, NumpySignalMode.FULL),
        noun([0x0000000000000000], [1]), [0.0])
    check("singleton convolve same",
        numpy_convolve(a4, v4, NumpySignalMode.SAME),
        noun([0x0000000000000000], [1]), [0.0])
    check("singleton convolve valid",
        numpy_convolve(a4, v4, NumpySignalMode.VALID),
        noun([0x0000000000000000], [1]), [0.0])
    check("singleton correlate full",
        numpy_correlate(a4, v4, NumpySignalMode.FULL),
        noun([0x0000000000000000], [1]), [0.0])
    check("singleton correlate same",
        numpy_correlate(a4, v4, NumpySignalMode.SAME),
        noun([0x0000000000000000], [1]), [0.0])
    check("singleton correlate valid",
        numpy_correlate(a4, v4, NumpySignalMode.VALID),
        noun([0x0000000000000000], [1]), [0.0])
    # nonfinite endpoints
    var a5 = noun([0xfff0000000000000, 0x3ff0000000000000, 0x4000000000000000, 0x0000000000000000, 0x7ff8000000000000], [5])
    var v5 = noun([0x0000000000000000, 0x4008000000000000], [2])
    check("nonfinite endpoints convolve full",
        numpy_convolve(a5, v5, NumpySignalMode.FULL),
        noun([0x7ff8000000000000, 0xfff0000000000000, 0x4008000000000000, 0x4018000000000000, 0x7ff8000000000000, 0x7ff8000000000000], [6]), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
    check("nonfinite endpoints convolve same",
        numpy_convolve(a5, v5, NumpySignalMode.SAME),
        noun([0x7ff8000000000000, 0xfff0000000000000, 0x4008000000000000, 0x4018000000000000, 0x7ff8000000000000], [5]), [0.0, 0.0, 0.0, 0.0, 0.0])
    check("nonfinite endpoints convolve valid",
        numpy_convolve(a5, v5, NumpySignalMode.VALID),
        noun([0xfff0000000000000, 0x4008000000000000, 0x4018000000000000, 0x7ff8000000000000], [4]), [0.0, 0.0, 0.0, 0.0])
    check("nonfinite endpoints correlate full",
        numpy_correlate(a5, v5, NumpySignalMode.FULL),
        noun([0xfff0000000000000, 0x7ff8000000000000, 0x4018000000000000, 0x0000000000000000, 0x7ff8000000000000, 0x7ff8000000000000], [6]), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
    check("nonfinite endpoints correlate same",
        numpy_correlate(a5, v5, NumpySignalMode.SAME),
        noun([0xfff0000000000000, 0x7ff8000000000000, 0x4018000000000000, 0x0000000000000000, 0x7ff8000000000000], [5]), [0.0, 0.0, 0.0, 0.0, 0.0])
    check("nonfinite endpoints correlate valid",
        numpy_correlate(a5, v5, NumpySignalMode.VALID),
        noun([0x7ff8000000000000, 0x4018000000000000, 0x0000000000000000, 0x7ff8000000000000], [4]), [0.0, 0.0, 0.0, 0.0])
    # underflow
    var a6 = noun([0x0000000000000001, 0x8000000000000000, 0x3ff0000000000000], [3])
    var v6 = noun([0x3fe0000000000000], [1])
    check("underflow convolve full",
        numpy_convolve(a6, v6, NumpySignalMode.FULL),
        noun([0x0000000000000000, 0x0000000000000000, 0x3fe0000000000000], [3]), [0.0, 0.0, 0.0])
    check("underflow convolve same",
        numpy_convolve(a6, v6, NumpySignalMode.SAME),
        noun([0x0000000000000000, 0x0000000000000000, 0x3fe0000000000000], [3]), [0.0, 0.0, 0.0])
    check("underflow convolve valid",
        numpy_convolve(a6, v6, NumpySignalMode.VALID),
        noun([0x0000000000000000, 0x0000000000000000, 0x3fe0000000000000], [3]), [0.0, 0.0, 0.0])
    check("underflow correlate full",
        numpy_correlate(a6, v6, NumpySignalMode.FULL),
        noun([0x0000000000000000, 0x0000000000000000, 0x3fe0000000000000], [3]), [0.0, 0.0, 0.0])
    check("underflow correlate same",
        numpy_correlate(a6, v6, NumpySignalMode.SAME),
        noun([0x0000000000000000, 0x0000000000000000, 0x3fe0000000000000], [3]), [0.0, 0.0, 0.0])
    check("underflow correlate valid",
        numpy_correlate(a6, v6, NumpySignalMode.VALID),
        noun([0x0000000000000000, 0x0000000000000000, 0x3fe0000000000000], [3]), [0.0, 0.0, 0.0])
    # ordinary width 11
    var a7 = noun([0xbfeb93012904f47a, 0xbff2d89129d6ba4e, 0xbfb610874e4e783f, 0x3fe2282a89599a1a, 0x3fb953de236140eb, 0xbfc01d2aba72ffe0, 0xbfd8da4d1e0fbeab, 0xbffaffa3a1694115, 0xbff92a98d415cacb, 0x3fcfc481812aab4c, 0x3fd8c5c05f5adfa0, 0x3fd8dbae4a497286, 0xbfd97e5f64e52e6c], [13])
    var v7 = noun([0xc0031cd3f440f615, 0xbff64899d006f901, 0x3feca01cbd2ae6e1, 0x3ffa962264cce3a9, 0x3faecb1466956600, 0x3fe78cb2ccf72d2b, 0x3fe2e364ab9f1709, 0xbffdfef02c267825, 0xbfced870cfdcbd34, 0x3fce488dec7f63c8, 0xbfd7539d24cba2b8], [11])
    check("ordinary width 11 convolve valid",
        numpy_convolve(a7, v7, NumpySignalMode.VALID),
        noun([0xc01a2f99d3ca9896, 0xc010ef17468e39d1, 0xbf92dfb7bad58490], [3]), [3.582136806326958e-14, 2.7043890406994285e-14, 2.0723955819016455e-14])
    check("ordinary width 11 correlate valid",
        numpy_correlate(a7, v7, NumpySignalMode.VALID),
        noun([0x401ed614ff148e5f, 0x40149f643d55af42, 0xc009c2b1515e171c], [3]), [4.293476921533062e-14, 3.9749669491120734e-14, 2.092264530059717e-14])
    # ordinary width 12
    var a8 = noun([0xbfaa400a260d2c33, 0xbfe461785dcbce69, 0x3feea65fb8b4ef2a, 0x3ff43da48fc08793, 0xbfbb07c7b5a0f632, 0xbfeae513bf331aa1, 0x3fdbf20e94248a8a, 0xbfe31cdd3ce71161, 0x3fe8ea55c83e6cca, 0x3ff7b2d09a29d91b, 0xbfbfedd5f9f5981c, 0xbff2e5c4cf11e619, 0x3fcab1030d0dfb6c, 0xbfc38cda555d1564], [14])
    var v8 = noun([0x3fe13c648b041108, 0xbff45924dae0c794, 0xc005487421bdaa05, 0xbfda807df0c7d983, 0x3fe3e6642d8f0ff7, 0x3ff63d7c0eaf7b8c, 0xbf7027057189cdaf, 0xbfc4d542b86de643, 0x3fdcdf20d39050fa, 0x3fc72af814e59543, 0xc00309b806e2cbd5, 0xbfebf9f25e954871], [12])
    check("ordinary width 12 convolve valid",
        numpy_convolve(a8, v8, NumpySignalMode.VALID),
        noun([0xc0017054c6b06b9a, 0xbfdad55cd4297256, 0x3fe11d96feae9d47], [3]), [4.455654702283516e-14, 3.797082917065043e-14, 5.2566959515606476e-14])
    check("ordinary width 12 correlate valid",
        numpy_correlate(a8, v8, NumpySignalMode.VALID),
        noun([0xbff7ab44faca186c, 0xbffa6265a07b6896, 0xbffe64b10cfffa84], [3]), [3.832217468127047e-14, 5.282623709378892e-14, 2.6642077750299856e-14])
