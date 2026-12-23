"""Build the port-fit CSV from release-matched Sphinx inventories and wheels."""

import argparse
import csv
import importlib
import inspect
from enum import StrEnum
from pathlib import Path
import types
import warnings
import zlib

import numpy as np
import scipy


class Fit(StrEnum):
    GREAT = "great"
    MIDDLE = "middle"
    TERRIBLE = "terrible"


def classify(name, obj):
    leaf = name.rsplit(".", 1)[-1]
    if name in {"numpy.packbits", "numpy.unpackbits", "numpy.binary_repr",
                "numpy.base_repr"}:
        return Fit.TERRIBLE, "Byte or text representation crosses the numeric noun boundary"
    if name in {"numpy.diff", "scipy.integrate.trapezoid", "scipy.integrate.cumulative_trapezoid"}:
        return Fit.MIDDLE, "Needs adjacent samples and an explicit interval traversal"
    if name.startswith(("numpy.emath.", "numpy.lib.scimath.")):
        return Fit.TERRIBLE, "Complex-valued domain extension"
    if leaf in {"test", "show_config", "show_runtime"}:
        return Fit.TERRIBLE, "Host runtime or testing machinery"
    if name in {"numpy.add", "numpy.subtract", "numpy.multiply", "numpy.divide",
                "numpy.true_divide", "numpy.minimum", "numpy.maximum",
                "numpy.power", "numpy.less", "numpy.greater", "numpy.logical_and",
                "numpy.logical_or", "numpy.equal", "numpy.not_equal"}:
        return Fit.GREAT, "Core numeric case fits an existing atomic dyad"
    if name in {"numpy.isfinite", "numpy.isinf", "numpy.isnan", "numpy.signbit",
                "numpy.isposinf", "numpy.isneginf", "numpy.logical_not"}:
        return Fit.GREAT, "Numeric classification fits the shared Boolean predicate map"
    if name.startswith("numpy.polynomial."):
        return Fit.MIDDLE, "Needs coefficient layout and polynomial basis conventions"
    families = {
        "numpy.ma": "Mask storage and propagation",
        "numpy.random": "Generator state and distribution contracts",
        "numpy.fft": "Complex transforms",
        "numpy.testing": "Python test machinery",
        "numpy.char": "Text arrays",
        "numpy.strings": "Text arrays",
        "numpy.ctypeslib": "Foreign memory interface",
        "numpy.f2py": "Python and Fortran interoperation",
        "numpy.rec": "Record storage",
        "scipy.io": "File formats and external storage",
        "scipy.datasets": "External datasets",
        "scipy.optimize": "Solver or callback infrastructure",
        "scipy.sparse": "Sparse storage and algorithms",
        "scipy.linalg.lapack": "Typed LAPACK interface",
        "scipy.linalg.blas": "Typed BLAS interface",
        "scipy.fft": "Transform conventions and backend",
        "scipy.fftpack": "Transform conventions and backend",
        "scipy.interpolate": "Interpolation models and boundary contracts",
    }
    for prefix, reason in families.items():
        if name.startswith(prefix + "."):
            return Fit.TERRIBLE, reason
    if name in {"scipy.special.expit", "scipy.special.entr", "scipy.special.softplus"} or (
        name.startswith(("numpy.", "scipy.special.")) and isinstance(obj, np.ufunc)
        and obj.nin == obj.nout == 1 and "d->d" in obj.types
    ):
        return Fit.GREAT, "Real unary kernel fits ScalarOp and Map"
    if leaf in {"load", "save", "savez", "savetxt", "loadtxt", "fromfile",
                "tofile", "dump", "dumps", "from_dlpack", "set_printoptions"}:
        return Fit.TERRIBLE, "Serialization, interoperation or process state"
    if name in {"numpy.sum", "numpy.mean", "numpy.reshape", "numpy.transpose",
                "numpy.ravel", "numpy.size", "numpy.shape"}:
        return Fit.GREAT, "Direct reduction or shape analogue in Mojj"
    if name.startswith("scipy.special."):
        return Fit.MIDDLE, "Requires a dedicated numerical kernel and domain checks"
    if name.startswith("scipy.stats."):
        return Fit.MIDDLE, "Requires statistical conventions and result handling"
    return Fit.MIDDLE, "Needs a dedicated adapter or algorithm beyond a direct scalar map"


def is_fortran_wrapper(obj):
    return (
        callable(obj)
        and not inspect.isclass(obj)
        and type(obj).__name__ == "fortran"
    )


def export_names(mod):
    names = getattr(mod, "__all__", None)
    if names is None:
        return [key for key in dir(mod) if not key.startswith("_")]
    keys = list(names)
    in_all = set(names)
    for key in dir(mod):
        if key.startswith("_") or key in in_all:
            continue
        if is_fortran_wrapper(getattr(mod, key, None)):
            keys.append(key)
    return keys


def discover(path, package):
    """Keep documentation roles separate from objects found at runtime."""
    header = path.read_bytes().split(b"\n", 4)
    version = header[2].decode().removeprefix("# Version: ")
    if not (package.__version__ == version or package.__version__.startswith(version + ".")):
        raise ValueError(f"{path} does not match {package.__version__}")
    roles, exports = {}, {}
    modules = set()
    for line in zlib.decompress(header[4]).decode().splitlines():
        name, role, *_ = line.split()
        if name.split(".")[0] != package.__name__ or any(
            part.startswith("_") for part in name.split(".")
        ):
            continue
        if role == "py:module":
            modules.add(name)
        elif role.startswith("py:"):
            roles[name] = role[3:]
    # Include public exports missing from Sphinx, especially ufuncs, aliases,
    # distribution objects and generated Fortran wrappers tagged as data.
    visited = set()
    while modules:
        module_name = modules.pop()
        if module_name in visited:
            continue
        visited.add(module_name)
        if module_name == "numpy.typing.mypy_plugin":
            continue  # optional static checker plugin
        mod = importlib.import_module(module_name)
        for key in export_names(mod):
            if key.startswith("_"):
                continue
            obj = getattr(mod, key)
            name = module_name + "." + key
            if isinstance(obj, types.ModuleType):
                if obj.__name__ == name and hasattr(mod, "__all__"):
                    modules.add(name)
            elif callable(obj) or inspect.isclass(obj):
                exports[name] = obj
    return roles, exports


def read_inventory(path, package):
    roles, exports = discover(path, package)
    rows = {name: (role, None) for name, role in roles.items()
            if role in {"function", "method"}}
    for name, obj in exports.items():
        if not inspect.isclass(obj):
            rows[name] = (rows.get(name, ("callable",))[0], obj)
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inventory_dir", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    with args.output.open("w", newline="") as output:
        writer = csv.writer(output, lineterminator="\n")
        writer.writerow(("api", "kind", "fit", "reason"))
        for package in (np, scipy):
            rows = read_inventory(args.inventory_dir / (package.__name__ + ".inv"), package)
            for name, (kind, obj) in sorted(rows.items()):
                writer.writerow((name, kind, *classify(name, obj)))


if __name__ == "__main__":
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", DeprecationWarning)
        main()
