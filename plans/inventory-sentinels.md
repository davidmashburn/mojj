# I1 · Inventory sentinels (NumPy 2.5.5 · SciPy 1.18.0)

Work package [I1](work-packages.md) compares pinned-release public APIs against [scientific.csv](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/scientific.csv) before I2 regenerates the census. Generator rules live in [inventory_scientific.py](https://github.com/davidmashburn/mojj/blob/2d4e828/tools/inventory_scientific.py) and [docs/inventory/README.md](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/README.md).

The table below records the original 6,203-row census. [The subsequent regeneration](https://github.com/davidmashburn/mojj/commit/5d1f899) added 774 Fortran wrapper rows on macOS, including both flagged sentinels. On December 2, the pinned generator at `5043369` independently reproduced the committed CSV byte for byte on emulated x86-64 Linux with CPython 3.13.18, NumPy 2.5.5 and SciPy 1.18.0. Both platforms yielded 6,977 qualified APIs with identical kinds, fit categories and reasons. CSV SHA-256 is `1404f3717422f0e7d656233428ef7d6652188fa0f7506f3fd075b137be509872`.

## Environment note

`pixi run python` in the Mojj checkout raised `ModuleNotFoundError: No module named 'numpy'`. Sentinel checks below use `uv run --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0` (the same pins as the inventory README reproduction block). Pixi did not provide the pinned imports.

## BLAS and LAPACK lookup helpers already in the CSV

These rows are **not** the Fortran `dgemm` / `dgesv` wrappers; they are SciPy’s Python helpers for choosing and loading BLAS/LAPACK implementations.

| Qualified name | CSV kind | CSV fit |
| --- | --- | --- |
| [scipy.linalg.blas.get_blas_funcs](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/scientific.csv) | function | terrible |
| [scipy.linalg.blas.find_best_blas_type](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/scientific.csv) | function | terrible |
| [scipy.linalg.lapack.get_lapack_funcs](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/scientific.csv) | function | terrible |
| [scipy.linalg.get_blas_funcs](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/scientific.csv) | function | middle |
| [scipy.linalg.get_lapack_funcs](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/scientific.csv) | function | middle |
| [scipy.linalg.find_best_blas_type](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/scientific.csv) | function | middle |
| [scipy.linalg.*.get_lapack_funcs](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/scientific.csv) (basic, decomp, decomp_cholesky, decomp_lu, decomp_qr, decomp_schur, decomp_svd, misc) | callable | middle |
| [scipy.linalg.misc.get_blas_funcs](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/scientific.csv) | callable | middle |

## Sentinel discrepancy table

| Sentinel | Release | Discovery source | In scientific.csv (exact name)? | Alias / related CSV rows | Proposed disposition |
| --- | --- | --- | --- | --- | --- |
| `numpy.ndarray` | NumPy 2.5.5 | Import (`uv` env): public array constructor class | No | Many `numpy.ndarray.*` methods (e.g. `numpy.ndarray.reshape`) | **Exclude:** census policy omits classes; only ndarray methods are enumerated ([README](https://github.com/davidmashburn/mojj/blob/2d4e828/docs/inventory/README.md)). Sphinx `objects.inv` has no `numpy.ndarray` entry. |
| `numpy.ndarray.shape` | NumPy 2.5.5 | Import: attribute on `numpy.ndarray` | No | `numpy.shape` (function, `great`) | **Exclude:** `shape` is an attribute, same as `dtype`. `numpy.shape` is a separate function already in the CSV, not an alias of the attribute. |
| `numpy.ndarray.dtype` | NumPy 2.5.5 | Import: attribute on `numpy.ndarray` | No | `numpy.dtype.newbyteorder` (method only); no `numpy.dtype` class row | **Exclude:** `dtype` on arrays is a property, not a census function/method; the `numpy.dtype` constructor is a class outside the class omission policy. |
| `scipy.linalg.blas.dgemm` | SciPy 1.18.0 | Import: `scipy.linalg.blas.dgemm`; Sphinx 1.18.0 `objects.inv` (`py:data`, [docs page](https://docs.scipy.org/doc/scipy-1.18.0/reference/generated/scipy.linalg.blas.dgemm.html)) | No | `scipy.linalg.blas.get_blas_funcs` (lookup helper, not `dgemm`) | **Add to census:** documented and importable. See the omission mechanism below. |
| `scipy.linalg.lapack.dgesv` | SciPy 1.18.0 | Import: `scipy.linalg.lapack.dgesv`; Sphinx 1.18.0 `objects.inv` (`py:data`, [docs page](https://docs.scipy.org/doc/scipy-1.18.0/reference/generated/scipy.linalg.lapack.dgesv.html)) | No | `scipy.linalg.lapack.get_lapack_funcs` (lookup helper, not `dgesv`) | **Add to census:** same omission as `dgemm`. |
| `numpy.add.reduce` | NumPy 2.5.5 | Import: method on `numpy.add` ufunc | No | `numpy.add` (`callable`, `great`); `numpy.ufunc.reduce` (`method`, `middle`) | **Already covered under another name:** per-ufunc `reduce` shares the documented `numpy.ufunc.reduce` contract; the callable row covers the dyad itself. |
| `scipy.sparse.csr_matrix` | SciPy 1.18.0 | Import: sparse matrix class constructor | No | `scipy.sparse.csr_matrix.*` methods only; `scipy.sparse.eye` (`function`, sparse constructor) | **Exclude:** class constructor outside the class omission policy; a function-style sparse constructor (`scipy.sparse.eye`) is already censused. |
| `numpy.random.Generator.normal` | NumPy 2.5.5 | Import: method on `numpy.random.Generator` | **Yes** | `numpy.random.default_rng` (factory, separate row) | **Already in the census:** exact row present (`terrible`, generator family rule). |
| `scipy.stats.Normal.pdf` | SciPy 1.18.0 | Import: method on `scipy.stats.Normal` | **Yes** | `scipy.stats.rv_continuous.pdf` (continuous base); no `scipy.stats.norm.pdf` row | **Already in the census:** exact row present (`middle`). Legacy `stats.norm.pdf` is an `rv_continuous` instance bound method and is not this row. |

## Why the original census missed `dgemm` and `dgesv`

Checked with `uv run --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0` on 2026-12-02. Both objects import, have type `builtins.fortran`, and are callable. Two generator paths miss them:

- Sphinx marks the symbols `py:data`. [inventory_scientific.py](https://github.com/davidmashburn/mojj/blob/2d4e828/tools/inventory_scientific.py) keeps `py:function` and `py:method` only.
- Runtime discovery is meant to add callable exports that Sphinx tagged as data. It iterates `__all__` when the module defines one. `dgemm` and `dgesv` are on `dir()` and absent from `__all__`.

## Summary

| Disposition | Count |
| --- | ---: |
| Add to census | 2 (`dgemm`, `dgesv`) |
| Already in the census | 2 (`Generator.normal`, `Normal.pdf`) |
| Already covered under another name | 1 (`numpy.add.reduce` via `numpy.ufunc.reduce`) |
| Exclude with reason | 4 (`ndarray` class, `ndarray.shape`, `ndarray.dtype`, `csr_matrix` class) |

No census regeneration was run for this deliverable (I1 scope only).