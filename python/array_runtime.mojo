"""Postfix instructions for named scientific sentences on rank 0–2 arrays."""

from std.math import isnan

from mojj._axis_reductions import REDUCTIONS, reduction_index
from mojj._mapped_numpy_sum import _mapped_numpy_sum
from mojj._mapped_numpy_truth import _composed_truth_kind
from mojj._predicate_words import PREDICATES, predicate_index
from mojj._scientific_dyad_words import SCIENTIFIC_DYADS, dyad_index
from mojj._scientific_names import scientific_name
from mojj._syntax import Kind, Syntax
from mojj.nouns import Noun, shape_size
from mojj._pairwise_sum import _Float64Source
from mojj.numpy_arrays import numpy_add, numpy_subtract, numpy_multiply, numpy_divide, numpy_diff, numpy_sum
from mojj.numpy_flip import numpy_flip, numpy_fliplr, numpy_flipud
from mojj.numpy_reductions import _Product, _Sum, numpy_mean, numpy_prod
from mojj._numpy_verbs import _statistic
from mojj.numpy_scans import numpy_cumsum, numpy_cumprod
from mojj.numpy_average import numpy_average
from mojj.scipy_logsumexp import scipy_special_logsumexp
from mojj.scipy_softmax import scipy_special_log_softmax, scipy_special_softmax
from mojj.matmul import matmul
from mojj.solve import solve
from mojj.numpy_signal import numpy_convolve, numpy_correlate
from mojj.numpy_searchsorted import numpy_searchsorted
from mojj.numpy_take import NumpyTakeMode, _TakeReader, _gather, numpy_take
from mojj.numpy_take_along_axis import _AlongAxisPlan, numpy_take_along_axis
from mojj._numpy_layout import _numpy_shape_size
from mojj.numpy_gradient import numpy_gradient
from mojj.diagonal import diagonal
from mojj.numpy_permutations import numpy_transpose
from mojj.numpy_sort import numpy_argsort, numpy_sort
from mojj.scipy_simpson import scipy_integrate_simpson
from mojj.scipy_cumulative_trapezoid import scipy_integrate_cumulative_trapezoid
from mojj.numpy_trapezoid import numpy_trapezoid
from mojj.numpy_unary import UnaryRegistry, _MappedUnaryRegistry
from mojj.numpy_predicates import _classify


struct ArrayStep(ImplicitlyCopyable, Equatable):
    var code: UInt8

    def __init__(out self, code: UInt8):
        self.code = code

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    def __ne__(self, other: Self) -> Bool:
        return self.code != other.code

    comptime PROGRAM = Self(16)
    comptime NAME = Self(17)
    comptime ADD = Self(18)
    comptime DIFF = Self(19)
    comptime SUM = Self(20)
    comptime SUM_AXIS = Self(21)
    comptime SUBTRACT = Self(25)
    comptime MULTIPLY = Self(26)
    comptime DIVIDE = Self(27)
    comptime CUMSUM = Self(28)
    comptime CUMPROD = Self(29)
    comptime CUMSUM_AXIS = Self(30)
    comptime CUMPROD_AXIS = Self(31)
    comptime SCIENTIFIC_UNARY = Self(32)
    comptime MEAN = Self(33)
    comptime MEAN_AXIS = Self(34)
    comptime PROD = Self(35)
    comptime PROD_AXIS = Self(36)
    comptime AXIS_REGION = Self(37)
    comptime REDUCTION = Self(38)
    comptime SCIENTIFIC_PREDICATE = Self(39)
    comptime FLIP = Self(40)
    comptime SCIENTIFIC_DYAD = Self(41)
    comptime NUMPY_SORT = Self(42)
    comptime NUMPY_ARGSORT = Self(43)
    comptime NUMPY_AVERAGE = Self(44)
    comptime NUMPY_AVERAGE_WEIGHTED = Self(45)
    comptime SCIPY_SPECIAL_LOGSUMEXP = Self(46)
    comptime SCIPY_SPECIAL_SOFTMAX = Self(47)
    comptime SCIPY_SPECIAL_LOG_SOFTMAX = Self(48)
    comptime NUMPY_CONVOLVE = Self(49)
    comptime NUMPY_CORRELATE = Self(50)
    comptime NUMPY_GRADIENT = Self(51)
    comptime NUMPY_SEARCHSORTED = Self(52)
    comptime NUMPY_FLIPUD = Self(53)
    comptime NUMPY_FLIPLR = Self(54)
    comptime NUMPY_TRANSPOSE = Self(55)
    comptime DIAGONAL = Self(56)
    comptime MATMUL = Self(57)
    comptime SOLVE = Self(58)
    comptime SCIPY_INTEGRATE_SIMPSON = Self(59)
    comptime SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID = Self(60)
    comptime NUMPY_TAKE = Self(61)
    comptime NAME_INT64 = Self(62)
    comptime NUMPY_TAKE_ALONG_AXIS = Self(63)
    comptime NUMPY_TRAPEZOID = Self(64)


comptime _NO_AXIS = UInt8(255)
comptime _AXIS_OPERAND_MAX = UInt8(4)
comptime _PREDICATE_COUNT = len(PREDICATES)


def _run_scientific_dyad(index: Int, x: Noun, y: Noun) raises -> Noun:
    comptime for i in range(len(SCIENTIFIC_DYADS)):
        comptime entry = SCIENTIFIC_DYADS[i]
        if index == i:
            return entry.apply(x, y)
    raise Error("invalid scientific dyad")


def _accepts_mask(tree: Syntax, index: Int) -> Bool:
    var consumer = tree.nodes[tree.nodes[index].a]
    if consumer.kind == Kind.NUMPY_SUM or consumer.kind == Kind.NUMPY_PROD:
        return True
    if consumer.kind != Kind.SCIENTIFIC_REDUCTION:
        return False
    if _composed_truth_kind(tree, index):
        return True
    # Index and integral reductions can consume a materialized mask without
    # being candidates for a fused truth fold.
    comptime argmin = reduction_index("numpy_argmin")
    comptime argmax = reduction_index("numpy_argmax")
    comptime nansum = reduction_index("numpy_nansum")
    comptime nanprod = reduction_index("numpy_nanprod")
    var reduction = reduction_index(scientific_name(tree.name_at(consumer.position)))
    return reduction == argmin or reduction == argmax or reduction == nansum or reduction == nanprod


def _check_predicate_composition(tree: Syntax, index: Int) raises:
    var node = tree.nodes[index]
    var consumer = tree.nodes[node.a]
    var producer = tree.nodes[node.b]
    if producer.kind != Kind.SCIENTIFIC_PREDICATE or not _accepts_mask(tree, index):
        raise Error("unsupported scientific operation at byte " + String(node.position))
    if consumer.a:
        var axis = tree.numbers[tree.nodes[consumer.a].a].integer
        if axis < -2 or axis > 1:
            raise Error("axis out of range for scientific reduction")


def emit_array(
    tree: Syntax, index: Int, mut steps: List[UInt8], capacity: Int,
    name_step: ArrayStep = ArrayStep.NAME,
) raises:
    var n = tree.nodes[index]
    if n.kind == Kind.NAME:
        steps.append(name_step.code)
        steps.append(UInt8(n.position % 256))
        steps.append(UInt8(n.position // 256))
        return
    if n.kind == Kind.COMPOSE or n.kind == Kind.FORK or n.kind == Kind.HOOK:
        raise Error("unsupported scientific operation at byte " + String(n.position))
    if n.kind != Kind.MONAD and n.kind != Kind.DYAD:
        raise Error("unsupported noun sentence at byte " + String(n.position))
    var op = tree.nodes[n.a]
    emit_array(tree, n.b, steps, capacity)
    if n.kind == Kind.DYAD:
        # Only a direct index binding changes input storage. Computed indices
        # retain their producer's contract (for example Float64 -> argsort).
        if (
            (op.kind == Kind.NUMPY_TAKE or op.kind == Kind.NUMPY_TAKE_ALONG_AXIS)
            and tree.nodes[n.c].kind == Kind.NAME
        ):
            emit_array(tree, n.c, steps, capacity, ArrayStep.NAME_INT64)
        else:
            emit_array(tree, n.c, steps, capacity)
        if op.kind == Kind.NUMPY_ADD:
            steps.append(ArrayStep.ADD.code)
        elif op.kind == Kind.NUMPY_SUBTRACT:
            steps.append(ArrayStep.SUBTRACT.code)
        elif op.kind == Kind.NUMPY_MULTIPLY:
            steps.append(ArrayStep.MULTIPLY.code)
        elif op.kind == Kind.NUMPY_DIVIDE:
            steps.append(ArrayStep.DIVIDE.code)
        elif op.kind == Kind.NUMPY_CONVOLVE:
            steps.append(ArrayStep.NUMPY_CONVOLVE.code)
        elif op.kind == Kind.NUMPY_CORRELATE:
            steps.append(ArrayStep.NUMPY_CORRELATE.code)
        elif op.kind == Kind.MATMUL:
            steps.append(ArrayStep.MATMUL.code)
        elif op.kind == Kind.SOLVE:
            steps.append(ArrayStep.SOLVE.code)
        elif op.kind == Kind.NUMPY_SEARCHSORTED:
            steps.append(ArrayStep.NUMPY_SEARCHSORTED.code)
        elif op.kind == Kind.NUMPY_TAKE:
            steps.append(ArrayStep.NUMPY_TAKE.code)
        elif op.kind == Kind.NUMPY_TAKE_ALONG_AXIS:
            steps.append(ArrayStep.NUMPY_TAKE_ALONG_AXIS.code)
            if op.a:
                var along_axis = tree.numbers[tree.nodes[op.a].a].integer
                steps.append(UInt8(along_axis + 2) if -2 <= along_axis <= 1 else 4)
            else:
                steps.append(UInt8(1))
        elif op.kind == Kind.SCIENTIFIC_DYAD:
            var index = dyad_index(scientific_name(tree.name_at(op.position)))
            if index < 0:
                raise Error("unsupported scientific operation at byte " + String(op.position))
            steps.append(ArrayStep.SCIENTIFIC_DYAD.code)
            steps.append(UInt8(index))
        elif op.kind == Kind.NUMPY_AVERAGE:
            steps.append(ArrayStep.NUMPY_AVERAGE_WEIGHTED.code)
            if not op.a:
                steps.append(_NO_AXIS)
            else:
                var avg_axis = tree.numbers[tree.nodes[op.a].a].integer
                steps.append(UInt8(avg_axis + 2) if -2 <= avg_axis <= 1 else 4)
        else:
            raise Error("unsupported scientific operation at byte " + String(op.position))
        return
    if n.kind == Kind.MONAD:
        if op.kind == Kind.COMPOSE and not _float_composition(tree, n.a):
            _check_predicate_composition(tree, n.a)
        emit_array_monad(tree, n.a, steps, capacity)
        return
    raise Error("unsupported scientific operation at byte " + String(op.position))


def _float_composition(tree: Syntax, index: Int) -> Bool:
    """Each word must take and return Float64 values."""
    var valid = List[Bool](length=index + 1, fill=False)
    for i in range(1, index + 1):
        var op = tree.nodes[i]
        if op.kind == Kind.COMPOSE:
            valid[i] = valid[op.a] and valid[op.b]
        else:
            valid[i] = op.kind in (Kind.SCIENTIFIC_UNARY, Kind.NUMPY_SUM, Kind.NUMPY_MEAN)
    return valid[index]


def emit_array_monad(tree: Syntax, index: Int, mut steps: List[UInt8], capacity: Int) raises:
    """Emit the validated composition in the authored order."""
    var op = tree.nodes[index]
    if op.kind == Kind.COMPOSE:
        # A shared verb can exceed the caller's buffer exponentially.
        # Keep the first excess byte so the ABI reports its usual error.
        # No prefix is returned to the caller on failure.
        if len(steps) > capacity:
            return
        emit_array_monad(tree, op.b, steps, capacity)
        if len(steps) <= capacity:
            emit_array_monad(tree, op.a, steps, capacity)
        return
    if op.kind == Kind.SCIENTIFIC_UNARY:
        steps.append(ArrayStep.SCIENTIFIC_UNARY.code)
        steps.append(UInt8(UnaryRegistry.index(scientific_name(tree.name_at(op.position)))))
        return
    elif op.kind == Kind.SCIENTIFIC_PREDICATE:
        steps.append(ArrayStep.SCIENTIFIC_PREDICATE.code)
        steps.append(UInt8(predicate_index(scientific_name(tree.name_at(op.position)))))
        return
    elif op.kind == Kind.SCIENTIFIC_REDUCTION:
        steps.append(ArrayStep.REDUCTION.code)
        steps.append(UInt8(Kind.SCIENTIFIC_REDUCTION.code))
        steps.append(UInt8(reduction_index(scientific_name(tree.name_at(op.position)))))
        if not op.a:
            steps.append(_NO_AXIS)
            return
    elif op.kind.is_statistic():
        steps.append(ArrayStep.REDUCTION.code)
        steps.append(UInt8(op.kind.code))
        if not op.a:
            steps.append(_NO_AXIS)
            return
    elif op.kind == Kind.NUMPY_DIFF:
        steps.append(ArrayStep.DIFF.code)
    elif op.kind == Kind.NUMPY_SORT:
        steps.append(ArrayStep.NUMPY_SORT.code)
    elif op.kind == Kind.NUMPY_ARGSORT:
        steps.append(ArrayStep.NUMPY_ARGSORT.code)
    elif op.kind == Kind.SCIPY_INTEGRATE_SIMPSON:
        steps.append(ArrayStep.SCIPY_INTEGRATE_SIMPSON.code)
    elif op.kind == Kind.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID:
        steps.append(ArrayStep.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID.code)
    elif op.kind == Kind.NUMPY_TRAPEZOID or op.kind == Kind.SCIPY_INTEGRATE_TRAPEZOID:
        steps.append(ArrayStep.NUMPY_TRAPEZOID.code)
    elif op.kind == Kind.NUMPY_GRADIENT:
        steps.append(ArrayStep.NUMPY_GRADIENT.code)
        return
    elif op.kind == Kind.NUMPY_FLIPUD:
        steps.append(ArrayStep.NUMPY_FLIPUD.code)
        return
    elif op.kind == Kind.NUMPY_FLIPLR:
        steps.append(ArrayStep.NUMPY_FLIPLR.code)
        return
    elif op.kind == Kind.NUMPY_TRANSPOSE:
        steps.append(ArrayStep.NUMPY_TRANSPOSE.code)
        return
    elif op.kind == Kind.DIAGONAL:
        steps.append(ArrayStep.DIAGONAL.code)
        return
    elif op.kind == Kind.NUMPY_AVERAGE:
        steps.append(ArrayStep.NUMPY_AVERAGE.code)
        if not op.a:
            steps.append(_NO_AXIS)
            return
        var avg_axis = tree.numbers[tree.nodes[op.a].a].integer
        steps.append(UInt8(avg_axis + 2) if -2 <= avg_axis <= 1 else 4)
        return
    elif op.kind == Kind.SCIPY_SPECIAL_LOGSUMEXP:
        steps.append(ArrayStep.SCIPY_SPECIAL_LOGSUMEXP.code)
        if not op.a:
            steps.append(_NO_AXIS)
            return
        var lse_axis = tree.numbers[tree.nodes[op.a].a].integer
        steps.append(UInt8(lse_axis + 2) if -2 <= lse_axis <= 1 else 4)
        return
    elif op.kind == Kind.SCIPY_SPECIAL_SOFTMAX:
        steps.append(ArrayStep.SCIPY_SPECIAL_SOFTMAX.code)
        if not op.a:
            steps.append(_NO_AXIS)
            return
        var softmax_axis = tree.numbers[tree.nodes[op.a].a].integer
        steps.append(UInt8(softmax_axis + 2) if -2 <= softmax_axis <= 1 else 4)
        return
    elif op.kind == Kind.SCIPY_SPECIAL_LOG_SOFTMAX:
        steps.append(ArrayStep.SCIPY_SPECIAL_LOG_SOFTMAX.code)
        if not op.a:
            steps.append(_NO_AXIS)
            return
        var log_softmax_axis = tree.numbers[tree.nodes[op.a].a].integer
        steps.append(UInt8(log_softmax_axis + 2) if -2 <= log_softmax_axis <= 1 else 4)
        return
    elif op.kind == Kind.NUMPY_FLIP:
        steps.append(ArrayStep.FLIP.code)
        if not op.a:
            return
        var flip_axis = tree.numbers[tree.nodes[op.a].a].integer
        steps.append(UInt8(flip_axis + 2) if -2 <= flip_axis <= 1 else _AXIS_OPERAND_MAX)
        return
    elif op.kind == Kind.NUMPY_SUM:
        steps.append(ArrayStep.SUM_AXIS.code if op.a else ArrayStep.SUM.code)
    elif op.kind == Kind.NUMPY_MEAN:
        steps.append(ArrayStep.MEAN_AXIS.code if op.a else ArrayStep.MEAN.code)
    elif op.kind == Kind.NUMPY_PROD:
        steps.append(ArrayStep.PROD_AXIS.code if op.a else ArrayStep.PROD.code)
    elif op.kind == Kind.NUMPY_CUMSUM:
        steps.append(ArrayStep.CUMSUM_AXIS.code if op.a else ArrayStep.CUMSUM.code)
    elif op.kind == Kind.NUMPY_CUMPROD:
        steps.append(ArrayStep.CUMPROD_AXIS.code if op.a else ArrayStep.CUMPROD.code)
    else:
        raise Error("unsupported scientific operation at byte " + String(op.position))
    if (
        not op.a and op.kind != Kind.NUMPY_DIFF and op.kind != Kind.NUMPY_SORT
        and op.kind != Kind.NUMPY_ARGSORT
        and op.kind != Kind.SCIPY_INTEGRATE_SIMPSON
        and op.kind != Kind.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID
        and op.kind != Kind.NUMPY_TRAPEZOID
        and op.kind != Kind.SCIPY_INTEGRATE_TRAPEZOID
        and op.kind != Kind.NUMPY_AVERAGE
    ):
        return
    var axis = tree.numbers[tree.nodes[op.a].a].integer if op.a else -1
    # For supported ranks all axes outside [-2,1] are equivalent errors.
    steps.append(UInt8(axis + 2) if -2 <= axis <= 1 else 4)
    return


@fieldwise_init
struct ArrayView(Copyable, Movable):
    var data: Optional[Pointer[Float64, MutUntrackedOrigin]]
    var count: Int
    var rank: Int
    var first: Int
    var second: Int

    def validated_shape(self) raises -> List[Int]:
        if self.rank < 0 or self.rank > 2:
            raise Error("scientific inputs require ranks zero through two")
        var dims = List[Int]()
        if self.rank >= 1:
            dims.append(self.first)
        if self.rank == 2:
            dims.append(self.second)
        if shape_size(dims) != self.count or self.count > Int.MAX // 8:
            raise Error("invalid scientific input shape or storage size")
        if self.count > 0:
            if not self.data:
                raise Error("null scientific input buffer")
            var address = UInt(self.data.value())
            if address % 8 != 0 or address > UInt.MAX - UInt(self.count) * 8:
                raise Error("invalid scientific input address range or alignment")
        return dims^

    def noun(self, name_step: ArrayStep = ArrayStep.NAME) raises -> Noun:
        var dims = self.validated_shape()
        if name_step == ArrayStep.NAME_INT64:
            # The descriptor is unchanged: the instruction supplies the storage
            # type. Read Int64 directly, never through a Float64 conversion.
            var integers = List[Int](capacity=self.count)
            if self.count:
                var pointer = Pointer[Int, MutUntrackedOrigin](
                    unsafe_from_address=Int(UInt(self.data.value()))
                )
                for i in range(self.count):
                    integers.append(pointer[unsafe_offset=i])
            var result = Noun(List[Int]())
            result.int_values = integers^
            result.set_shape(dims)
            return result^
        var data = List[Float64](capacity=self.count)
        for i in range(self.count):
            data.append(self.data.value()[unsafe_offset=i])
        var result = Noun.from_owned_float64(data^)
        result.set_shape(dims)
        return result^


@fieldwise_init
struct _Lane[o: Origin[mut=False]](_Float64Source, Movable):
    var data: Pointer[Float64, Self.o]

    def at(self, index: Int) -> Float64:
        return self.data[unsafe_offset=index]


@fieldwise_init
struct _AddedLane[scalar_offset: Bool, a: Origin[mut=False], b: Origin[mut=False]](_Float64Source, Movable):
    var lane: _Lane[Self.a]
    var offset: _Lane[Self.b]

    def at(self, index: Int) -> Float64:
        return self.lane.at(index) + self.offset.at(0 if Self.scalar_offset else index)


@fieldwise_init
struct _FirstDifference[S: _Float64Source & Movable & Deinitable](_Float64Source):
    var source: Self.S
    var stride: Int

    def at(self, index: Int) -> Float64:
        return self.source.at(index + self.stride) - self.source.at(index)


def _consume[S: _Float64Source](source: S, op: ArrayStep, extent: Int, stride: Int) -> Float64:
    if op == ArrayStep.MEAN_AXIS:
        return _Sum[True].source_lane(source, 0, extent, stride)
    if op == ArrayStep.PROD_AXIS:
        return _Product.source_lane(source, 0, extent, stride)
    return _Sum[False].source_lane(source, 0, extent, stride)


def _consume_lane[S: _Float64Source & Movable & Deinitable](
    var source: S, diff: Bool, op: ArrayStep, extent: Int, stride: Int,
) -> Float64:
    if diff:
        return _consume(_FirstDifference(source^, stride), op, extent, stride)
    return _consume(source, op, extent, stride)


def _reduce_buffers[last_axis: Bool, a: Origin[mut=False], b: Origin[mut=False]](
    matrix: Pointer[Float64, a], offset: Pointer[Float64, b], rows: Int, width: Int,
    add: Bool, diff: Bool, op: ArrayStep,
) raises -> Noun:
    var extent = max(0, (width if last_axis else rows) - Int(diff))
    var count = rows if last_axis else width
    var stride = 1 if last_axis else width
    if count > Int.MAX // 8:
        raise Error("numpy result storage byte count overflows Int")
    if extent == 0:
        var empty_value = _consume(_Lane(matrix), op, 0, 1)
        return Noun.from_owned_float64(List[Float64](length=count, fill=empty_value))
    var values = List[Float64](capacity=count)
    for i in range(count):
        var start = i * width if last_axis else i
        var lane = _Lane(matrix.unsafe_offset(start))
        if add:
            var offsets = _Lane(offset.unsafe_offset(0 if last_axis else i))
            values.append(_consume_lane(_AddedLane[not last_axis, _, _](lane^, offsets^), diff, op, extent, stride))
        else:
            values.append(_consume_lane(lane^, diff, op, extent, stride))
    return Noun.from_owned_float64(values^)


@fieldwise_init
struct _AxisRegion(ImplicitlyCopyable):
    var add: Bool
    var diff: Bool
    var op: ArrayStep
    var axis: Int
    var valid: Bool
    var end: Int

    def reduce[a: Origin[mut=False], b: Origin[mut=False]](
        self, matrix: Pointer[Float64, a], offset: Pointer[Float64, b], rows: Int, width: Int,
    ) raises -> Optional[Noun]:
        var result: Noun
        if self.axis % 2 == 1:
            result = _reduce_buffers[True](matrix, offset, rows, width, self.add, self.diff, self.op)
        else:
            result = _reduce_buffers[False](matrix, offset, rows, width, self.add, self.diff, self.op)
        # A fused lane can select a different operand's NaN payload.
        # Re-execute the original instructions over the original operands.
        for value in result.float_values:
            if isnan(value):
                return None
        return result^


def _read_axis_region(
    program: Pointer[UInt8, ImmutAnyOrigin], size: Int, pc: Int,
) raises -> _AxisRegion:
    var end = pc
    if end >= size:
        raise Error("incomplete scientific axis region")
    var add = ArrayStep(program[unsafe_offset=end]) == ArrayStep.ADD
    end += Int(add)
    if end >= size:
        raise Error("incomplete scientific axis region")
    var diff = ArrayStep(program[unsafe_offset=end]) == ArrayStep.DIFF
    if diff:
        end += 2
    if end + 1 >= size or (not add and not diff):
        raise Error("incomplete scientific axis region")
    var op = ArrayStep(program[unsafe_offset=end])
    var axis = Int(program[unsafe_offset=end + 1])
    if op != ArrayStep.SUM_AXIS and op != ArrayStep.MEAN_AXIS and op != ArrayStep.PROD_AXIS:
        raise Error("invalid scientific axis region consumer")
    var valid = axis < 4
    if diff:
        var diff_axis = Int(program[unsafe_offset=end - 1])
        valid = valid and diff_axis < 4 and diff_axis % 2 == axis % 2
    return _AxisRegion(add, diff, op, axis, valid, end + 2)


def _borrow_closed_region(
    program: Pointer[UInt8, ImmutAnyOrigin], size: Int,
    views: Pointer[ArrayView, ImmutAnyOrigin], nviews: Int,
) raises -> Optional[Noun]:
    # The leading marker precedes NAME [NAME ADD] [DIFF axis] REDUCE axis.
    # On a shape miss or a NaN result, the interpreter starts at the first NAME.
    if size < 3 or ArrayStep(program[unsafe_offset=1]) != ArrayStep.NAME:
        raise Error("invalid closed scientific axis region")
    var left = Int(program[unsafe_offset=2])
    var right = left
    var pc = 3
    var two_names = pc < size and ArrayStep(program[unsafe_offset=pc]) == ArrayStep.NAME
    if two_names:
        if pc + 1 >= size:
            raise Error("missing scientific input index")
        right = Int(program[unsafe_offset=pc + 1])
        pc += 2
    var region = _read_axis_region(program, size, pc)
    if region.end != size or region.add != two_names:
        raise Error("invalid closed scientific axis region")
    if left >= nviews:
        raise Error("invalid scientific input index")
    ref matrix = views[unsafe_offset=left]
    _ = matrix.validated_shape()
    if right >= nviews:
        raise Error("invalid scientific input index")
    ref offset = views[unsafe_offset=right]
    if region.add:
        _ = offset.validated_shape()
    # Empty views may carry a null pointer. Their eager operations need no input copy.
    if not region.valid or matrix.rank != 2 or not matrix.count:
        return None
    if region.add and (offset.rank != 1 or offset.count != matrix.second):
        return None
    return region.reduce(matrix.data.value(), offset.data.value(), matrix.first, matrix.second)


def _borrow_take(
    program: Pointer[UInt8, ImmutAnyOrigin],
    views: Pointer[ArrayView, ImmutAnyOrigin], nviews: Int,
    axis: Optional[Int] = None,
) raises -> Noun:
    # The caller recognizes a complete direct-name flat or along-axis take.
    # Validate in eager operand order before reading either borrowed buffer.
    var left = Int(program[unsafe_offset=1])
    var right = Int(program[unsafe_offset=3])
    if left >= nviews:
        raise Error("invalid scientific input index")
    ref data = views[unsafe_offset=left]
    var source_dims = data.validated_shape()
    if right >= nviews:
        raise Error("invalid scientific input index")
    ref indices = views[unsafe_offset=right]
    var dims = indices.validated_shape()
    var values: Optional[Pointer[Float64, ImmutAnyOrigin]] = None
    var positions: Optional[Pointer[Int, ImmutAnyOrigin]] = None
    if data.count:
        values = Pointer[Float64, ImmutAnyOrigin](unsafe_from_address=Int(UInt(data.data.value())))
    if indices.count:
        positions = Pointer[Int, ImmutAnyOrigin](unsafe_from_address=Int(UInt(indices.data.value())))
    var source = _TakeReader(Float64(0), values)
    var index_reader = _TakeReader(Int(0), positions)
    var gathered: List[Float64]
    if axis:
        var plan = _AlongAxisPlan(source_dims, dims, axis.value(), 8)
        gathered = plan.gather(source, index_reader, Float64(0))
        dims = plan.dims.copy()
    else:
        _ = _numpy_shape_size["numpy_take"](source_dims, 8)
        _ = _numpy_shape_size["numpy_take"](dims, 8)
        gathered = _gather(
            source, index_reader, indices.count, NumpyTakeMode.RAISE,
            1, data.count, 1, indices.count,
        )
    var result = Noun.from_owned_float64(gathered^)
    result.set_shape(dims)
    return result^


def _try_axis_region(
    program: Pointer[UInt8, ImmutAnyOrigin], size: Int, mut pc: Int, mut stack: List[Noun],
) raises:
    var region = _read_axis_region(program, size, pc)
    if not region.valid:
        return
    var top = len(stack) - 1
    var matrix = top - Int(region.add)
    if matrix < 0:
        raise Error("missing scientific operand")
    # Only the Float64 reduction can consume these buffers directly. Run
    # the original instructions for computed Int64 or Bool operands.
    if not stack[matrix].is_float64() or not stack[top].is_float64():
        return
    if stack[matrix].rank != 2:
        return
    var width = stack[matrix]._axis_length(1)
    if region.add and (not stack[top].is_vector() or stack[top].length() != width):
        return
    var result = region.reduce(
        stack[matrix].float_values.unsafe_ptr(), stack[top].float_values.unsafe_ptr(),
        stack[matrix]._axis_length(0), width,
    )
    if result:
        _ = stack.pop()
        if region.add:
            _ = stack.pop()
        stack.append(result.take())
        pc = region.end


comptime _STORAGE_FLOAT64 = 0
comptime _STORAGE_BOOL = 1
comptime _STORAGE_INT64 = 2


def _scientific_reduction(index: Int, y: Noun, axis: Optional[Int]) raises -> Noun:
    # The same typed kernel validates computed nouns in both front ends.
    comptime for i in range(len(REDUCTIONS)):
        comptime entry = REDUCTIONS[i]
        if index == i:
            return entry.kernel(y, axis, keepdims=False)
    raise Error("invalid scientific reduction")


def _try_mapped_sum(index: Int, consumer: ArrayStep, y: Noun) raises -> Optional[Float64]:
    """Match an adjacent map and axis-free reduction against the native kernels."""
    if consumer != ArrayStep.SUM and consumer != ArrayStep.MEAN:
        return None
    comptime for producer in range(len(_MappedUnaryRegistry.words)):
        comptime word = _MappedUnaryRegistry.words[producer]
        comptime registered = UnaryRegistry.index(word.describe())
        if index == registered:
            if consumer == ArrayStep.SUM:
                return _mapped_numpy_sum[False, producer](y)
            return _mapped_numpy_sum[True, producer](y)
    return None


def _array_storage(noun: Noun) raises -> Int:
    if noun.is_float64():
        return _STORAGE_FLOAT64
    if noun.is_bool():
        return _STORAGE_BOOL
    if noun.is_int():
        return _STORAGE_INT64
    raise Error("unsupported scientific result storage")


def _run_predicate(index: Int, y: Noun) raises -> Noun:
    comptime for i in range(len(PREDICATES)):
        if index == i:
            return _classify[PREDICATES[i].classifier](y)
    raise Error("invalid scientific predicate")


def _array_data(noun: Noun) raises -> UInt:
    if noun.is_scalar():
        if noun.is_float64():
            return UInt(Pointer(to=noun.float_value))
        if noun.is_bool():
            return UInt(Pointer(to=noun.bool_value))
        return UInt(Pointer(to=noun.int_value))
    if noun.is_float64():
        return UInt(noun.float_values.unsafe_ptr())
    if noun.is_bool():
        return UInt(noun.bool_values.unsafe_ptr())
    return UInt(noun.int_values.unsafe_ptr())


@fieldwise_init
struct ArrayResult(ImplicitlyCopyable):
    var owner: UInt
    var data: UInt
    var rank: Int
    var first: Int
    var second: Int
    var storage: Int


def run_array(
    program: Pointer[UInt8, ImmutAnyOrigin], size: Int,
    views: Pointer[ArrayView, ImmutAnyOrigin], nviews: Int,
) raises -> Noun:
    if (
        size == 5 and ArrayStep(program[]) == ArrayStep.NAME
        and ArrayStep(program[unsafe_offset=2]) == ArrayStep.NAME_INT64
        and ArrayStep(program[unsafe_offset=4]) == ArrayStep.NUMPY_TAKE
    ):
        return _borrow_take(program, views, nviews)
    if (
        size == 6 and ArrayStep(program[]) == ArrayStep.NAME
        and ArrayStep(program[unsafe_offset=2]) == ArrayStep.NAME_INT64
        and ArrayStep(program[unsafe_offset=4]) == ArrayStep.NUMPY_TAKE_ALONG_AXIS
        and program[unsafe_offset=5] < _AXIS_OPERAND_MAX
    ):
        return _borrow_take(program, views, nviews, Int(program[unsafe_offset=5]) - 2)
    var pc = 0
    if ArrayStep(program[]) == ArrayStep.AXIS_REGION:
        var borrowed = _borrow_closed_region(program, size, views, nviews)
        if borrowed:
            return borrowed.take()
        pc += 1
    var stack = List[Noun]()
    while pc < size:
        var op = ArrayStep(program[unsafe_offset=pc])
        pc += 1
        if op == ArrayStep.NAME or op == ArrayStep.NAME_INT64:
            if pc >= size:
                raise Error("missing scientific input index")
            var index = Int(program[unsafe_offset=pc])
            pc += 1
            if index >= nviews:
                raise Error("invalid scientific input index")
            stack.append(views[unsafe_offset=index].noun(op))
            continue
        if len(stack) == 0:
            raise Error("missing scientific operand")
        if op == ArrayStep.AXIS_REGION:
            _try_axis_region(program, size, pc, stack)
            continue
        var y = stack.pop()
        if op == ArrayStep.SCIENTIFIC_DYAD:
            if pc >= size:
                raise Error("missing scientific dyad operation index")
            if len(stack) == 0:
                raise Error("missing scientific operand")
            var index = Int(program[unsafe_offset=pc])
            pc += 1
            var x = stack.pop()
            stack.append(_run_scientific_dyad(index, x, y))
        elif op == ArrayStep.SCIENTIFIC_UNARY:
            if pc >= size:
                raise Error("missing scientific unary operation index")
            var index = Int(program[unsafe_offset=pc])
            pc += 1
            if pc < size:
                var consumer = ArrayStep(program[unsafe_offset=pc])
                var folded = _try_mapped_sum(index, consumer, y)
                # On a miss leave the reduction for the next interpreter step.
                if folded:
                    stack.append(Noun(folded.take()))
                    pc += 1
                    continue
            stack.append(UnaryRegistry.run(index, y))
        elif op == ArrayStep.SCIENTIFIC_PREDICATE:
            if pc >= size:
                raise Error("missing scientific predicate index")
            var index = Int(program[unsafe_offset=pc])
            pc += 1
            if index < 0 or index >= _PREDICATE_COUNT:
                raise Error("invalid scientific predicate")
            if not y.is_float64():
                raise Error("scientific predicates require a Float64 noun")
            stack.append(_run_predicate(index, y))
        elif op == ArrayStep.REDUCTION:
            if size - pc < 2:
                raise Error("missing scientific reduction or axis")
            var kind = Kind(Int(program[unsafe_offset=pc]))
            pc += 1
            if kind == Kind.SCIENTIFIC_REDUCTION:
                if size - pc < 2:
                    raise Error("missing scientific reduction or axis")
                var reduction = Int(program[unsafe_offset=pc])
                pc += 1
                var encoded = program[unsafe_offset=pc]
                pc += 1
                var axis: Optional[Int] = None
                if encoded != _NO_AXIS:
                    if encoded >= 4:
                        raise Error("axis out of range for scientific reduction")
                    axis = Int(encoded) - 2
                stack.append(_scientific_reduction(reduction, y, axis))
            else:
                var encoded = program[unsafe_offset=pc]
                pc += 1
                var axis: Optional[Int] = None
                if encoded != _NO_AXIS:
                    if encoded >= 4:
                        raise Error("axis out of range for scientific reduction")
                    axis = Int(encoded) - 2
                stack.append(_statistic(kind, y, axis))
        elif op == ArrayStep.SUM:
            stack.append(numpy_sum(y))
        elif op == ArrayStep.MEAN:
            stack.append(numpy_mean(y))
        elif op == ArrayStep.PROD:
            stack.append(numpy_prod(y))
        elif op == ArrayStep.CUMSUM:
            stack.append(numpy_cumsum(y))
        elif op == ArrayStep.CUMPROD:
            stack.append(numpy_cumprod(y))
        elif op == ArrayStep.FLIP:
            if pc < size and program[unsafe_offset=pc] <= _AXIS_OPERAND_MAX:
                var encoded = program[unsafe_offset=pc]
                pc += 1
                if encoded >= _AXIS_OPERAND_MAX:
                    raise Error("axis out of range for scientific reduction")
                stack.append(numpy_flip(y, Int(encoded) - 2))
            else:
                stack.append(numpy_flip(y))
        elif op == ArrayStep.NUMPY_AVERAGE_WEIGHTED:
            if pc >= size:
                raise Error("missing scientific axis")
            if len(stack) == 0:
                raise Error("missing scientific operand")
            var average_encoded = Int(program[unsafe_offset=pc])
            pc += 1
            var x = stack.pop()
            if average_encoded == Int(_NO_AXIS):
                stack.append(numpy_average(x, weights=y))
            else:
                if average_encoded >= 4:
                    raise Error("axis out of range for scientific reduction")
                stack.append(numpy_average(x, average_encoded - 2, weights=y))
        elif op == ArrayStep.NUMPY_AVERAGE:
            if pc >= size:
                raise Error("missing scientific axis")
            var average_encoded = Int(program[unsafe_offset=pc])
            pc += 1
            if average_encoded == Int(_NO_AXIS):
                stack.append(numpy_average(y))
            else:
                if average_encoded >= 4:
                    raise Error("axis out of range for scientific reduction")
                stack.append(numpy_average(y, average_encoded - 2))
        elif op == ArrayStep.SCIPY_SPECIAL_LOGSUMEXP:
            if pc >= size:
                raise Error("missing scientific axis")
            var logsumexp_encoded = Int(program[unsafe_offset=pc])
            pc += 1
            if logsumexp_encoded == Int(_NO_AXIS):
                stack.append(scipy_special_logsumexp(y))
            else:
                if logsumexp_encoded >= 4:
                    raise Error("axis out of range for scientific reduction")
                stack.append(scipy_special_logsumexp(y, logsumexp_encoded - 2))
        elif op == ArrayStep.SCIPY_SPECIAL_SOFTMAX:
            if pc >= size:
                raise Error("missing scientific axis")
            var softmax_encoded = Int(program[unsafe_offset=pc])
            pc += 1
            if softmax_encoded == Int(_NO_AXIS):
                stack.append(scipy_special_softmax(y))
            else:
                if softmax_encoded >= 4:
                    raise Error("axis out of range for scientific reduction")
                stack.append(scipy_special_softmax(y, softmax_encoded - 2))
        elif op == ArrayStep.SCIPY_SPECIAL_LOG_SOFTMAX:
            if pc >= size:
                raise Error("missing scientific axis")
            var log_softmax_encoded = Int(program[unsafe_offset=pc])
            pc += 1
            if log_softmax_encoded == Int(_NO_AXIS):
                stack.append(scipy_special_log_softmax(y))
            else:
                if log_softmax_encoded >= 4:
                    raise Error("axis out of range for scientific reduction")
                stack.append(scipy_special_log_softmax(y, log_softmax_encoded - 2))
        elif op == ArrayStep.NUMPY_GRADIENT:
            stack.append(numpy_gradient(y))
        elif op == ArrayStep.NUMPY_FLIPUD:
            stack.append(numpy_flipud(y))
        elif op == ArrayStep.NUMPY_FLIPLR:
            stack.append(numpy_fliplr(y))
        elif op == ArrayStep.NUMPY_TRANSPOSE:
            stack.append(numpy_transpose(y))
        elif op == ArrayStep.DIAGONAL:
            stack.append(diagonal(y))
        elif op == ArrayStep.DIFF or op == ArrayStep.NUMPY_SORT or op == ArrayStep.NUMPY_ARGSORT or op == ArrayStep.SCIPY_INTEGRATE_SIMPSON or op == ArrayStep.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID or op == ArrayStep.NUMPY_TRAPEZOID or op == ArrayStep.SUM_AXIS or op == ArrayStep.MEAN_AXIS or op == ArrayStep.PROD_AXIS or op == ArrayStep.CUMSUM_AXIS or op == ArrayStep.CUMPROD_AXIS:
            if pc >= size:
                raise Error("missing scientific axis")
            var encoded = Int(program[unsafe_offset=pc])
            pc += 1
            if op == ArrayStep.NUMPY_SORT or op == ArrayStep.NUMPY_ARGSORT or op == ArrayStep.SCIPY_INTEGRATE_SIMPSON or op == ArrayStep.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID or op == ArrayStep.NUMPY_TRAPEZOID:
                if encoded >= 4:
                    raise Error("axis out of range for scientific reduction")
            var axis = encoded - 2
            if op == ArrayStep.DIFF:
                stack.append(numpy_diff(y, axis))
            elif op == ArrayStep.NUMPY_SORT:
                stack.append(numpy_sort(y, axis))
            elif op == ArrayStep.SCIPY_INTEGRATE_SIMPSON:
                stack.append(scipy_integrate_simpson(y, axis=axis))
            elif op == ArrayStep.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID:
                stack.append(scipy_integrate_cumulative_trapezoid(y, axis=axis))
            elif op == ArrayStep.NUMPY_TRAPEZOID:
                stack.append(numpy_trapezoid(y, axis=axis))
            elif op == ArrayStep.NUMPY_ARGSORT:
                stack.append(numpy_argsort(y, axis))
            elif op == ArrayStep.CUMSUM_AXIS:
                stack.append(numpy_cumsum(y, axis))
            elif op == ArrayStep.CUMPROD_AXIS:
                stack.append(numpy_cumprod(y, axis))
            elif op == ArrayStep.MEAN_AXIS:
                stack.append(numpy_mean(y, axis))
            elif op == ArrayStep.PROD_AXIS:
                stack.append(numpy_prod(y, axis))
            else:
                stack.append(numpy_sum(y, axis))
        elif len(stack):
            var x = stack.pop()
            if op == ArrayStep.ADD:
                stack.append(numpy_add(x, y))
            elif op == ArrayStep.SUBTRACT:
                stack.append(numpy_subtract(x, y))
            elif op == ArrayStep.MULTIPLY:
                stack.append(numpy_multiply(x, y))
            elif op == ArrayStep.DIVIDE:
                stack.append(numpy_divide(x, y))
            elif op == ArrayStep.NUMPY_CONVOLVE:
                stack.append(numpy_convolve(x, y))
            elif op == ArrayStep.NUMPY_CORRELATE:
                stack.append(numpy_correlate(x, y))
            elif op == ArrayStep.MATMUL:
                stack.append(matmul(x, y))
            elif op == ArrayStep.SOLVE:
                stack.append(solve(x, y))
            elif op == ArrayStep.NUMPY_SEARCHSORTED:
                stack.append(numpy_searchsorted(x, y))
            elif op == ArrayStep.NUMPY_TAKE:
                stack.append(numpy_take(x, y))
            elif op == ArrayStep.NUMPY_TAKE_ALONG_AXIS:
                if pc >= size:
                    raise Error("missing scientific axis")
                var along_encoded = Int(program[unsafe_offset=pc])
                pc += 1
                if along_encoded >= 4:
                    raise Error("axis out of range for numpy_take_along_axis")
                stack.append(numpy_take_along_axis(x, y, along_encoded - 2))
            else:
                raise Error("invalid scientific operation or arity")
        else:
            raise Error("invalid scientific operation or arity")
    if len(stack) != 1:
        raise Error("scientific program requires one result")
    return stack.pop()
