# Float64 unary references

The typed noun functions and the matching expression words accept Float64
scalars and arrays and preserve shape, including empty axes. Every result owns
its storage. Integer and Boolean inputs raise. The words have no axis or dyad.

The offline replay compares 64 values per word to NumPy 2.5.5 or
SciPy 1.18.0 on scalar, vector and matrix inputs, including NaN, infinities,
signed zero, subnormals and domain boundaries. It checks signed zero and
infinity by bits and NaN by class. Square root and absolute value must match
exactly. Other finite, nonzero results must agree within four ULP and have the
same sign. Both the source and package test targets run the replay.

Regenerate the replay or run the larger precision experiment from the repository
root with Python 3.13.

```sh
uv run --no-project --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0 python tests/numpy/unary/generate.py
uv run --no-project --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0 python tests/numpy/unary/compare_backends.py
```

On macOS arm64 with Mojo 1.1.0, the second command compared 8,192 inputs per
word. Mojj's largest observed finite error was one ULP for tanh, with exact
observed results for the other nine words and matching exceptional classes.
For the same inputs, Mojo's standard exp, log and log1p exceeded four ULP on
3,936, 3,910 and 2,978 finite values, respectively. The native words use
libm for these functions. The existing Sqrt and Expm1 scalar kernels use
the standard implementation. The SciPy word matches the reference's zero
at −710, where Mojj's existing stable Expit still produces a subnormal.
These measurements cover one CPU platform and a sample of Float64 inputs.
