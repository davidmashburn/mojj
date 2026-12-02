"""Postfix instructions for named scientific sentences on rank 0–2 arrays."""

from mojj._syntax import Kind, Syntax
from mojj.nouns import Noun, shape_size
from mojj.numpy_arrays import _Float64Source, _source_axis_sum, numpy_add, numpy_diff, numpy_sum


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
    comptime ADD_DIFF_ROW_SUM = Self(22)
    comptime ADD_ROW_SUM = Self(23)
    comptime DIFF_ROW_SUM = Self(24)


def emit_array(tree: Syntax, index: Int, mut steps: List[UInt8]) raises:
    var n = tree.nodes[index]
    if n.kind == Kind.NAME:
        steps.append(ArrayStep.NAME.code)
        steps.append(UInt8(n.position % 256))
        steps.append(UInt8(n.position // 256))
        return
    if n.kind != Kind.MONAD and n.kind != Kind.DYAD:
        raise Error("unsupported noun sentence at byte " + String(n.position))
    var op = tree.nodes[n.a]
    emit_array(tree, n.b, steps)
    if n.kind == Kind.DYAD and op.kind == Kind.NUMPY_ADD:
        emit_array(tree, n.c, steps)
        steps.append(ArrayStep.ADD.code)
        return
    if n.kind == Kind.MONAD and (op.kind == Kind.NUMPY_DIFF or op.kind == Kind.NUMPY_SUM):
        if op.kind == Kind.NUMPY_SUM and op.a == 0:
            steps.append(ArrayStep.SUM.code)
            return
        steps.append(ArrayStep.DIFF.code if op.kind == Kind.NUMPY_DIFF else ArrayStep.SUM_AXIS.code)
        var axis = tree.numbers[tree.nodes[op.a].a].integer if op.a else -1
        # For supported ranks all axes outside [-2,1] are equivalent errors.
        steps.append(UInt8(axis + 2) if -2 <= axis <= 1 else 4)
        return
    raise Error("unsupported scientific operation at byte " + String(op.position))


@fieldwise_init
struct ArrayView(Copyable, Movable):
    var data: Optional[Pointer[Float64, MutUntrackedOrigin]]
    var count: Int
    var rank: Int
    var first: Int
    var second: Int

    def noun(self) raises -> Noun:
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
        var data = List[Float64](capacity=self.count)
        for i in range(self.count):
            data.append(self.data.value()[unsafe_offset=i])
        var result = Noun.from_owned_float64(data^)
        result.set_shape(dims)
        return result^


@fieldwise_init
struct _Row[o: Origin[mut=False]](_Float64Source, Movable):
    var data: Pointer[Float64, Self.o]

    def at(self, index: Int) -> Float64:
        return self.data[unsafe_offset=index]


@fieldwise_init
struct _AddedRow[a: Origin[mut=False], b: Origin[mut=False]](_Float64Source, Movable):
    var row: _Row[Self.a]
    var offset: _Row[Self.b]

    def at(self, index: Int) -> Float64:
        return self.row.at(index) + self.offset.at(index)


@fieldwise_init
struct _FirstDifference[S: _Float64Source & Movable & Deinitable](_Float64Source):
    var source: Self.S

    def at(self, index: Int) -> Float64:
        return self.source.at(index + 1) - self.source.at(index)


def _reduce_row[diff: Bool, S: _Float64Source & Movable & Deinitable](var source: S, width: Int) -> Float64:
    comptime if diff:
        return _source_axis_sum(_FirstDifference(source^), 0, width - 1, 1)
    else:
        return _source_axis_sum(source, 0, width, 1)


def _row_sum[add: Bool, diff: Bool](
    matrix: Noun, offset: Noun, diff_axis: Int, sum_axis: Int,
) raises -> Noun:
    # The interpreter has already snapshotted every input into an owned noun.
    var dims = matrix.dims()
    var eligible = matrix.rank == 2 and (sum_axis == -1 or sum_axis == 1)
    comptime if diff:
        eligible = eligible and (diff_axis == -1 or diff_axis == 1)
    comptime if add:
        eligible = eligible and offset.is_vector() and offset.length() == dims[1]
    if not eligible:
        comptime if add:
            var added = numpy_add(matrix, offset)
            comptime if diff:
                return numpy_sum(numpy_diff(added, diff_axis), sum_axis)
            else:
                return numpy_sum(added, sum_axis)
        else:
            return numpy_sum(numpy_diff(matrix, diff_axis), sum_axis)
    var rows = dims[0]
    var width = dims[1]
    if rows > Int.MAX // 8:
        raise Error("numpy result storage byte count overflows Int")
    var sums = List[Float64](length=rows, fill=0.0)
    if width > Int(diff):
        for i in range(rows):
            var row = _Row(matrix.float_values.unsafe_ptr() + i * width)
            comptime if add:
                sums[i] = _reduce_row[diff](_AddedRow(row^, _Row(offset.float_values.unsafe_ptr())), width)
            else:
                sums[i] = _reduce_row[diff](row^, width)
    return Noun.from_owned_float64(sums^)


@fieldwise_init
struct ArrayResult(ImplicitlyCopyable):
    var owner: UInt
    var data: UInt
    var rank: Int
    var first: Int
    var second: Int


def run_array(
    program: Pointer[UInt8, ImmutAnyOrigin], size: Int,
    views: Pointer[ArrayView, ImmutAnyOrigin], nviews: Int,
) raises -> Noun:
    var stack = List[Noun]()
    var pc = 0
    while pc < size:
        var op = ArrayStep(program[unsafe_offset=pc])
        pc += 1
        if op == ArrayStep.NAME:
            if pc >= size:
                raise Error("missing scientific input index")
            var index = Int(program[unsafe_offset=pc])
            pc += 1
            if index >= nviews:
                raise Error("invalid scientific input index")
            stack.append(views[unsafe_offset=index].noun())
            continue
        if len(stack) == 0:
            raise Error("missing scientific operand")
        var y = stack.pop()
        if op == ArrayStep.ADD_DIFF_ROW_SUM or op == ArrayStep.DIFF_ROW_SUM or op == ArrayStep.ADD_ROW_SUM:
            var diff = op != ArrayStep.ADD_ROW_SUM
            if size - pc < 1 + Int(diff):
                raise Error("missing scientific axis")
            var diff_axis = -1
            if diff:
                diff_axis = Int(program[unsafe_offset=pc]) - 2
                pc += 1
            var sum_axis = Int(program[unsafe_offset=pc]) - 2
            pc += 1
            if op == ArrayStep.DIFF_ROW_SUM:
                stack.append(_row_sum[False, True](y, y, diff_axis, sum_axis))
            else:
                if not len(stack):
                    raise Error("missing scientific operand")
                var x = stack.pop()
                if diff:
                    stack.append(_row_sum[True, True](x, y, diff_axis, sum_axis))
                else:
                    stack.append(_row_sum[True, False](x, y, diff_axis, sum_axis))
            continue
        if op == ArrayStep.SUM:
            stack.append(numpy_sum(y))
        elif op == ArrayStep.DIFF or op == ArrayStep.SUM_AXIS:
            if pc >= size:
                raise Error("missing scientific axis")
            var axis = Int(program[unsafe_offset=pc]) - 2
            pc += 1
            if op == ArrayStep.DIFF:
                stack.append(numpy_diff(y, axis))
            else:
                stack.append(numpy_sum(y, axis))
        elif op == ArrayStep.ADD and len(stack):
            var x = stack.pop()
            stack.append(numpy_add(x, y))
        else:
            raise Error("invalid scientific operation or arity")
    if len(stack) != 1:
        raise Error("scientific program requires one result")
    return stack.pop()
