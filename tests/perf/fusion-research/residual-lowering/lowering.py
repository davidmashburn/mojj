"""Trial-local lowering of the *bound production program*, never source matching."""
import ctypes as ct
from dataclasses import dataclass
from enum import IntEnum
from types import FunctionType, SimpleNamespace


class Region(IntEnum):
    RESIDUAL_ROW_SUM = 1


class Unary(IntEnum):
    # Private production registry wire values, checked against the real parser.
    SQRT = 4
    ABSOLUTE = 5


class Axis(IntEnum):
    # Production encodes signed axes as axis + 2.
    LAST = 1
    ROWS = 3


class Status(IntEnum):
    OK = 0
    REPLAY = 5


@dataclass(frozen=True)
class Plan:
    original: bytes
    names: tuple[str, ...]
    left: int
    right: int
    axis: Axis

    @property
    def code(self):
        return bytes((Region.RESIDUAL_ROW_SUM, self.left, self.right, self.axis))


def match(program, names, name_steps, step):
    """One closed, exact stack pattern; names are operand-table symbols.

    Do not decode arbitrary programs into an invented intermediate tree. The
    production parser/binder already emits the needed postorder representation.
    Unknown instructions, extra operations, axis 0 and order changes refuse.
    """
    if len(program) != 11 or not 1 <= len(names) <= 2:
        return None
    if any(kind is not step.NAME for kind in name_steps):
        return None
    if (program[0] != step.NAME or program[2] != step.NAME
            or program[4:10] != bytes((step.SUBTRACT, step.SCIENTIFIC_UNARY,
                                      Unary.ABSOLUTE, step.SCIENTIFIC_UNARY,
                                      Unary.SQRT, step.SUM_AXIS))):
        return None
    if program[10] not in Axis:
        return None
    left, right = program[1], program[3]
    if {left, right} != set(range(len(names))):
        return None
    return Plan(program, tuple(names), left, right, Axis(program[10]))


def lower_prepared(module, eager, library):
    """Keep the original binding code/closure, replacing only native dispatch.

    This is deliberately private reflection for an experiment, not a new public
    prepare hook. Both fallback and lowered calls use the unchanged binding's
    keyword/dtype/layout checks, output copy, and finally-release protocol.
    """
    # Reading just the nonlocals avoids inspect.getclosurevars' full bytecode
    # disassembly/global resolution in CPython 3.13. Only these cells are used.
    closure = {name: cell.cell_contents for name, cell in
               zip(eager.__code__.co_freevars, eager.__closure__ or ())}
    if not {"program", "names", "name_steps"} <= closure.keys():
        return eager, None
    plan = match(closure["program"], closure["names"], closure["name_steps"],
                 module._arrays.Step)
    if plan is None:
        return eager, None
    code = plan.code
    original_entry = module._native.library.mojj_python_run_array

    def dispatch(program, size, views, nviews, output, diagnostic, capacity):
        status = library.lowered_run(code, len(code), views, nviews,
                                     output, diagnostic, capacity)
        if status == Status.REPLAY:
            return original_entry(program, size, views, nviews, output, diagnostic, capacity)
        return status

    proxy = SimpleNamespace(mojj_python_run_array=dispatch,
                            mojj_python_release_array=library.lowered_release)
    shadow = SimpleNamespace(**{**vars(module._native), "library": proxy})
    lowered = FunctionType(eager.__code__, {**eager.__globals__, "_native": shadow},
                           closure=eager.__closure__)
    return lowered, plan


def prepare(module, library, source):
    return lower_prepared(module, module.prepare(source), library)


def load_library(module, path):
    library = ct.PyDLL(str(path))
    library.lowered_run.argtypes = module._native.library.mojj_python_run_array.argtypes
    library.lowered_run.restype = ct.c_int32
    library.lowered_release.argtypes = [ct.c_size_t]
    library.lowered_release.restype = None
    return library
