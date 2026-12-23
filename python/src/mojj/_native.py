"""Private, synchronous ctypes binding to the versioned Mojj C ABI."""
from __future__ import annotations

import ctypes
from enum import Enum, IntEnum
from pathlib import Path
import sys


class Operation(Enum):
    SQUARE = "square"
    MEAN = "mean"


class Form(Enum):
    SCALAR = "scalar"
    VECTOR = "vector"


class Status(IntEnum):
    OK = 0
    INVALID_ARGUMENT = 1
    SIZE_OVERFLOW = 2
    DOMAIN_ERROR = 3
    NATIVE_ERROR = 4


class PreparedMarker(IntEnum):
    SCALAR = 64


ABI_VERSION = 5
PROGRAM_CAPACITY = 1 + 3 * 64  # Bounded bytecode budget, including any result prefix.
DIAGNOSTIC_CAPACITY = 1024
DOUBLE_POINTER = ctypes.POINTER(ctypes.c_double)
BYTE_POINTER = ctypes.POINTER(ctypes.c_uint8)


class ArrayView(ctypes.Structure):
    _fields_ = [
        ("data", ctypes.c_void_p), ("count", ctypes.c_ssize_t),
        ("rank", ctypes.c_ssize_t), ("first", ctypes.c_ssize_t), ("second", ctypes.c_ssize_t),
    ]


class ArrayResult(ctypes.Structure):
    _fields_ = [
        ("owner", ctypes.c_size_t), ("data", ctypes.c_size_t),
        ("rank", ctypes.c_ssize_t), ("first", ctypes.c_ssize_t), ("second", ctypes.c_ssize_t),
        ("storage", ctypes.c_ssize_t),
    ]


def _check_macos(release: str, minimum: tuple[int, int, int]) -> None:
    try:
        parts = tuple(map(int, release.split(".")))
    except ValueError as error:
        raise ImportError(f"Cannot determine macOS version from {release!r}") from error
    if (parts + (0, 0))[:3] < minimum:
        required = ".".join(map(str, minimum))
        raise ImportError(f"This Mojj build requires macOS {required} or later, found {release}")


def _load() -> ctypes.PyDLL:
    if sys.platform == "darwin":
        from platform import mac_ver
        from ._deployment import MINIMUM_MACOS

        _check_macos(mac_ver()[0], MINIMUM_MACOS)
        filename = "libmojj_python.dylib"
    elif sys.platform.startswith("linux"):
        filename = "libmojj_python.so"
    else:
        raise ImportError(f"Mojj's local Python binding does not support {sys.platform}")
    path = Path(__file__).resolve().parent / filename
    try:
        library = ctypes.PyDLL(str(path))  # Retain the GIL throughout evaluation.
        version = library.mojj_python_abi_version
        version.argtypes = []
        version.restype = ctypes.c_uint32
        actual = version()
        if actual != ABI_VERSION:
            raise ImportError(f"Mojj ABI mismatch at {path}: expected {ABI_VERSION}, got {actual}")
        scalar_arguments = [ctypes.c_double, DOUBLE_POINTER, ctypes.c_ssize_t,
                            BYTE_POINTER, ctypes.c_ssize_t]
        vector_arguments = [DOUBLE_POINTER, ctypes.c_ssize_t, DOUBLE_POINTER,
                            ctypes.c_ssize_t, BYTE_POINTER, ctypes.c_ssize_t]
        for operation in Operation:
            for form, arguments in ((Form.SCALAR, scalar_arguments), (Form.VECTOR, vector_arguments)):
                function = getattr(library, f"mojj_python_{operation.value}_{form.value}")
                function.argtypes = arguments
                function.restype = ctypes.c_int32
        library.mojj_python_prepare.argtypes = [
            ctypes.c_char_p, ctypes.c_ssize_t, BYTE_POINTER, ctypes.c_ssize_t,
            ctypes.POINTER(ctypes.c_ssize_t), BYTE_POINTER, ctypes.c_ssize_t,
        ]
        library.mojj_python_prepare.restype = ctypes.c_int32
        library.mojj_python_run_prepared.argtypes = [ctypes.c_char_p, ctypes.c_ssize_t, *vector_arguments]
        library.mojj_python_run_prepared.restype = ctypes.c_int32
        library.mojj_python_run_array.argtypes = [
            ctypes.c_char_p, ctypes.c_ssize_t, ctypes.POINTER(ArrayView), ctypes.c_ssize_t,
            ctypes.POINTER(ArrayResult), BYTE_POINTER, ctypes.c_ssize_t,
        ]
        library.mojj_python_run_array.restype = ctypes.c_int32
        library.mojj_python_release_array.argtypes = [ctypes.c_size_t]
        library.mojj_python_release_array.restype = None
        return library
    except (OSError, AttributeError) as error:
        raise ImportError(
            f"Cannot load Mojj's compiled Python library at {path}: {error}. "
            "Build and install python/ in the pinned Pixi environment; "
            "the local installation also needs that environment's Mojo runtime."
        ) from error


library = _load()


def check_status(code: int, diagnostic: ctypes.Array) -> None:
    try:
        status = Status(code)
    except ValueError as error:
        raise RuntimeError(f"Mojj returned unknown native status {code}") from error
    if status is Status.OK:
        return
    message = bytes(diagnostic).split(b"\0", 1)[0].decode("utf-8", errors="replace")
    message = message or f"Mojj native failure ({status.name})"
    exception = {
        Status.INVALID_ARGUMENT: ValueError,
        Status.SIZE_OVERFLOW: OverflowError,
        Status.DOMAIN_ERROR: ValueError,
        Status.NATIVE_ERROR: RuntimeError,
    }[status]
    raise exception(message)
