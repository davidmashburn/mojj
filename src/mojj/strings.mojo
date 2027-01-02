"""Compile literal J phrases into the same typed verbs used by Mojo callers."""
from std.collections import List
from std.math import isnan
from std.sys import size_of
from ._atomic import AtomicKernel
from ._verb_base import _numeric_int
from ._adjacent_sum import _adjacent_sum, _adjacent_terms
from ._optimizer import (
    _Syntax, _is_sum_product, _is_sum, _is_pair_mean, _suffix_sum,
    _reduce_map, _FoldPlan, _fold_plan, _fold_values, _sum_pair_means, _fold_map, _mapped_numpy_producer,
)
from ._mapped_numpy_sum import _mapped_numpy_sum
from ._mapped_numpy_truth import (
    _can_count_mask_axis, _composed_truth_kind, _mapped_numpy_truth, _supports_truth_axis,
)
from .numpy_predicates import _validate_predicate_input
from .numpy_trapezoid import _validate_trapezoid_input
from .numpy_arrays import (
    _all_finite, _has_nan, _has_signaling_nan, _validate_diff_input,
    _boolean_broadcast, _broadcast, _numeric_broadcast, numpy_add,
)
from .numpy_take import NumpyTakeMode, _take_shapes
from .numpy_truth import _Truth, _validate_truth_input
from ._recipes import _BODIES, _LOG_EXPIT, _RECIPES, _definition_index, _ordered_body, _recipe_axis, _recipe_index, _recipe_predicate
from ._predicate_words import PREDICATES, _PredicateWord, predicate_index
from ._scientific_dyad_words import SCIENTIFIC_DYADS, _ScientificDyadWord, dyad_index
from ._vector_region import _VectorRegion
from ._window_product import _is_window_product, _window_product
from ._seeded_flood import SeededFlood
from ._syntax import Kind, NumberKind, Part, WordRole
from ._scalar_derivative import ScalarDerivative
from .array_modifiers import Dot, Prefix, Rank, Suffix, rank_dyad
from .arrays import (
    ShapeReshape, Iota, RavelAppend, Stitch, Laminate, Gather, Head, Tail,
    Drop, Curtail, ReverseRotate, Transpose, _control, _slice_counts,
)
from .circle import Circle
from .numpy_unary import UnaryRegistry
from ._scientific_names import scientific_name
from ._axis_reductions import REDUCTIONS, _AxisReduction, reduction_index
from ._numpy_layout import _axis
from ._numpy_verbs import NumpyVerb
from .numpy_permutations import _validate as _validate_permutation
from ._noun_storage import _validate_float64, _validate_int64, _validate_owned
from .dense import Diagonal, Matmul, Solve
from .diagonal import diagonal_dot
from .modifiers import BondVerbs, Reflex, Repeat
from .nouns import Noun, NounDType, NounProvider, VECTOR_RANK
from .predicates import (
    Equal, Unequal, Less, Greater, LessEqual, GreaterEqual, MatchHalve,
    Complement, Or, And, _BooleanBody,
)
from .real_verbs import FloorMin, CeilingMax, MagnitudeResidue, Power, Logarithm
from .verbs import (
    Verb, Plus, Minus, Times, Divide, Squared, Doubled, Root, _numeric_dyad,
    Left, Right, Tally, Insert, Hook, Fork, ComposeAll, Atop,
    BindLeftNoun, BindRightNoun, ConstantNoun,
)


def _dyadic_root[phrase: StringSlice[ImmStaticOrigin], index: Int]() -> Int:
    comptime syntax = _Syntax[phrase].ast
    comptime assert syntax.error == "", syntax.error
    comptime assert syntax.part == Part.VERB
    comptime assert not syntax.nodes[syntax.root].bad_dyad
    comptime assert _ordered_body(syntax, index, Kind.DYAD), "forward reference in definition"
    return syntax.root


struct _MaximumBody[Floats: Verb, Integers: Verb, Masks: Verb](AtomicKernel):
    @staticmethod
    def describe() -> String:
        return CeilingMax.describe()

    @staticmethod
    def dyad_dtype(x: NounDType, y: NounDType) -> NounDType:
        return CeilingMax.dyad_dtype(x, y)

    @staticmethod
    def scalar_dyad(x: Noun, y: Noun) raises -> Noun:
        # Promote after agreement, before reversing the order. In particular
        # an Int.MIN paired with a float must never be negated as an Int.
        var dtype = Self.dyad_dtype(x.dtype, y.dtype)
        if dtype == NounDType.FLOAT64:
            return Self.Floats.dyad(Noun(x.as_float()), Noun(y.as_float()))
        if dtype == NounDType.INT:
            return Self.Integers.dyad(Noun(_numeric_int(x)), Noun(_numeric_int(y)))
        return Self.Masks.dyad(Noun(x.as_bool()), Noun(y.as_bool()))


def _integer_pair[Op: Verb](left: Int, right: Int) raises -> Int:
    return Op.dyad(Noun(left), Noun(right)).as_int()


def _add_integer[Body: Verb](left: Int, right: Int, operation: String) raises -> Int:
    try:
        return _integer_pair[Body](left, right)
    except:
        # Report the first overflowing pair as addition, not subtraction.
        return Plus._int_dyad(left, right, operation)


def _add_float[Body: Verb](left: Float64, right: Float64) raises -> Float64:
    var x = Noun(left)
    var y = Noun(right)
    # Keep native NaN selection, including invalid infinity sums.
    if not _all_finite(x) or not _all_finite(y):
        return Plus.float64_dyad(left, right)
    return Body.dyad(x, y).as_float()


@no_inline
def _native_vector_sum(y: Noun) raises -> Noun:
    # Keep a single addition loop. A compiler can swap the operands of
    # floating addition, changing which of two NaN payloads survives.
    return Insert[Plus].monad(y)


def _boolean_pair[Op: Verb](left: Bool, right: Bool) raises -> Bool:
    return Op.dyad(Noun(left), Noun(right)).as_bool()


def _fits_reverse_indices(atoms: Int) -> Bool:
    # Signed iota builds Int indices even for one-byte Bool atoms.
    return atoms <= Int.MAX // size_of[Int]()


def _fits_iota_fold[reference: Bool = True](extents: List[Int]) -> Bool:
    # Repeated append copies each partial digit vector. Bound this work
    # and the Cartesian table in reference mode, even for skinny grids.
    # The shortcut can skip larger folds when their intermediates fit.
    comptime MAX_CELLS = 4096 if reference else Int.MAX // size_of[Noun]()
    comptime MAX_WIDTH = 256 if reference else MAX_CELLS
    var cells = 1
    for extent in extents:
        # A zero can conceal a huge suffix. Check before abs(Int.MIN).
        if extent == 0 or extent < -MAX_WIDTH or extent > MAX_WIDTH:
            return False
        var width = abs(extent)
        if cells > MAX_CELLS // width:
            return False
        cells *= width
    return True


def _fits_transpose_grid(atoms: Int) -> Bool:
    # Each table collects at most one cell per atom. A zero extent can
    # hide an arbitrarily large earlier grid, even with no output atoms.
    return atoms > 0 and atoms <= Int.MAX // size_of[Noun]()


def _fits_stitch_cells(x: Noun, y: Noun) -> Bool:
    # Rank constructs prototype rows or iterates empty cells where the
    # native kernel only computes a shape. Preserve its diagnostics too.
    if x.length() == 0 or y.length() == 0:
        return False
    if not x.is_scalar() and not y.is_scalar() and x._axis_length(0) != y._axis_length(0):
        return False
    # On positive axes max(a, b) <= a*b. Each padded side therefore
    # has at most x.length()*y.length() atoms. Check bytes before rank
    # starts collecting row results, without multiplying the lengths.
    return x.length() <= (Int.MAX // (2 * size_of[Float64]())) // y.length()


def _join_input[kind: Kind](x: Noun, y: Noun) -> Bool:
    # Both directions need the same domain. Outside it, keep the
    # diagnostics and evaluation order of the form the caller wrote.
    try:
        _validate_owned(x)
        _validate_owned(y)
    except:
        return False
    comptime if kind == Kind.STITCH:
        return _fits_stitch_cells(x, y)
    else:
        comptime assert kind == Kind.LAMINATE
        return True


def _insertion_input(x: Noun, y: Noun) -> Bool:
    if not x.is_vector() or not x.is_int() or not y.is_int():
        return False
    try:
        _validate_int64(x)
        _validate_int64(y)
    except:
        return False
    # Preserve the table shape check even though the shortcut never builds it.
    if y.length() and x.length() > Int.MAX // y.length():
        return False
    # Counting has a meaning on unsorted rows too. Binary search requires
    # each comparison column to be a true prefix followed by a false suffix.
    for i in range(1, x.length()):
        if x.int_values[i] < x.int_values[i - 1]:
            return False
    return True


def _copy_input(x: Noun, y: Noun) -> Bool:
    if not x.is_vector() or not x.is_int() or y.is_scalar():
        return False
    try:
        _validate_int64(x)
        _validate_owned(y)
        if x.length() != y.axis_length(0):
            return False
    except:
        return False
    # Keep the written prefix sums, sites and comparison table representable.
    comptime capacity = Int.MAX // size_of[Int]()
    var total = 0
    for count in x.int_values:
        if count < 0 or count > capacity - total:
            return False
        total += count
    return total == 0 or x.length() <= capacity // total


def _panel_input(y: Noun, cumulative: Bool) -> Bool:
    # The written verbs pair leading items. The kernels integrate the last
    # axis. They agree on vectors, except the prefix kernel rejects empty input.
    if not y.is_float64() or not y.is_vector() or (cumulative and not y.length()):
        return False
    if len(y._dimensions) or len(y.int_values) or len(y.bool_values):
        return False
    # Preserve operand-dependent NaN bits and invalid infinity operations.
    return _all_finite(y)


struct _Value[source: StringSlice[ImmStaticOrigin], node: Int, session: Bool = False, optimize: Bool = True](NounProvider):
    @staticmethod
    def value() raises -> Noun:
        comptime ast = (
            _Syntax[Self.source, Self.session].lowered if Self.optimize
            else _Syntax[Self.source, Self.session].ast
        )
        comptime current = ast.nodes[Self.node]
        comptime if current.kind == Kind.LITERAL:
            comptime first = current.a
            comptime count = current.b
            comptime if count == 1:
                comptime number = ast.numbers[first]
                comptime if number.kind == NumberKind.REAL:
                    return Noun(number.real)
                elif number.kind == NumberKind.BOOLEAN:
                    return Noun(Bool(number.integer))
                else:
                    return Noun(number.integer)
            else:
                var real = False
                var boolean = True
                comptime for index in range(count):
                    comptime number = ast.numbers[first + index]
                    real = real or number.kind == NumberKind.REAL
                    boolean = boolean and number.kind == NumberKind.BOOLEAN
                if real:
                    var values = List[Float64]()
                    comptime for index in range(count):
                        comptime number = ast.numbers[first + index]
                        values.append(number.real)
                    return Noun(values^)
                elif boolean:
                    var values = List[Bool]()
                    comptime for index in range(count):
                        comptime number = ast.numbers[first + index]
                        values.append(Bool(number.integer))
                    return Noun(values^)
                else:
                    var values = List[Int]()
                    comptime for index in range(count):
                        comptime number = ast.numbers[first + index]
                        values.append(number.integer)
                    return Noun(values^)
        elif current.kind == Kind.MONAD:
            comptime V = _Verb[Self.source, current.a, Self.session, Self.optimize]
            comptime B = _Value[Self.source, current.b, Self.session, Self.optimize]
            return V.monad(B.value())
        elif current.kind == Kind.DYAD:
            comptime V = _Verb[Self.source, current.a, Self.session, Self.optimize]
            comptime B = _Value[Self.source, current.b, Self.session, Self.optimize]
            comptime C = _Value[Self.source, current.c, Self.session, Self.optimize]
            return V.dyad(B.value(), C.value())
        elif current.kind == Kind.NAME:
            raise Error("session names in a derived verb require a literal operand")
        else:
            raise Error("Mojj internal: expected noun node")

    @staticmethod
    def describe() -> String:
        comptime ast = _Syntax[Self.source, Self.session].ast
        comptime current = ast.nodes[Self.node]
        comptime if current.kind == Kind.LITERAL:
            var result = String("")
            comptime for index in range(current.b):
                if index > 0:
                    result += " "
                comptime number = ast.numbers[current.a + index]
                if number.kind == NumberKind.REAL:
                    result += String(number.real)
                else:
                    result += String(number.integer)
            return result
        elif current.kind == Kind.MONAD:
            comptime V = _Verb[Self.source, current.a, Self.session, Self.optimize]
            comptime B = _Value[Self.source, current.b, Self.session, Self.optimize]
            return "monad(" + V.describe() + ", " + B.describe() + ")"
        elif current.kind == Kind.DYAD:
            comptime V = _Verb[Self.source, current.a, Self.session, Self.optimize]
            comptime B = _Value[Self.source, current.b, Self.session, Self.optimize]
            comptime C = _Value[Self.source, current.c, Self.session, Self.optimize]
            return "dyad(" + V.describe() + ", " + B.describe() + ", " + C.describe() + ")"
        else:
            return "invalid noun"


struct _VerbAt[index: Int, *candidates: Verb]:
    comptime Type = Self.candidates[Self.index]


struct _Verb[
    source: StringSlice[ImmStaticOrigin], node: Int, session: Bool = False, optimize: Bool = True,
    body_axis: Optional[Int] = None,
](Verb):
    comptime ast = (_Syntax[Self.source, Self.session].lowered if Self.optimize
                    else _Syntax[Self.source, Self.session].ast)
    comptime current = Self.ast.nodes[Self.node]
    comptime recipe = _recipe_index(Self.ast, Self.node) if Self.optimize else -1
    comptime dyadic_recipe = _recipe_index(Self.ast, Self.node, Kind.DYAD) if Self.optimize else -1
    comptime fold = _fold_plan(Self.ast, Self.node) if Self.optimize else _FoldPlan()
    comptime adjacent_terms = _adjacent_terms(Self.ast, Self.node)
    comptime Region = _VectorRegion[Self.source, Self.node, Self.session]
    comptime rank_operand = Self.current.b if Self.current.kind == Kind.RANK else 0
    comptime repeat_count = Self.ast.repeat_count(Self.current.b) if Self.current.kind == Kind.REPEAT else 0
    comptime has_axis = Self.current.kind.accepts_axis() and (Self.current.a != 0 or Bool(Self.body_axis))
    comptime axis = (
        Self.body_axis.value() if Self.body_axis else
        (Self.ast.numbers[Self.ast.nodes[Self.current.a].a].integer if Self.has_axis else 0)
    )
    comptime predicate = predicate_index(scientific_name(Self.ast.name_at(Self.current.position))) if Self.current.kind == Kind.SCIENTIFIC_PREDICATE else 0
    comptime definition = _definition_index(
        Self.ast, Self.node, inherited_axis=Bool(Self.body_axis),
    ) if not Self.optimize else -1
    comptime dyadic_definition = _definition_index(Self.ast, Self.node, Kind.DYAD) if not Self.optimize else -1
    comptime entropy_dyad = dyad_index(scientific_name(Self.ast.name_at(Self.current.position))) if Self.current.kind == Kind.SCIENTIFIC_DYAD else 0
    comptime unary_index = UnaryRegistry.index(scientific_name(Self.ast.name_at(Self.current.position))) if Self.current.kind == Kind.SCIENTIFIC_UNARY else 0
    comptime reduction = reduction_index(scientific_name(Self.ast.name_at(Self.current.position))) if Self.current.kind == Kind.SCIENTIFIC_REDUCTION else 0
    # These child types remain lazy: leaves do not instantiate unused children.
    comptime A = _Verb[Self.source, Self.current.a, Self.session, Self.optimize, Self.body_axis]
    comptime B = _Verb[Self.source, Self.current.b, Self.session, Self.optimize, Self.body_axis]
    comptime C = _Verb[Self.source, Self.current.c, Self.session, Self.optimize, Self.body_axis]
    comptime ValueA = _Value[Self.source, Self.current.a, Self.session, Self.optimize]
    comptime ValueB = _Value[Self.source, Self.current.b, Self.session, Self.optimize]
    # Match Kind's indices. Parser-only kinds occupy slots but never execute as
    # verbs. Each selected type keeps its own ranks, kernels, and description.
    comptime Implementation = _VerbAt[
        Self.current.kind.code,
        Right,
        Left,
        Plus,
        Minus,
        Times,
        Divide,
        Squared,
        Doubled,
        Root,
        Tally,
        Right,  # CAP
        Right,  # LITERAL
        Insert[Self.A],
        ComposeAll[Self.A, Self.B],
        Atop[Self.A, Self.B],
        Right,  # BIND
        Hook[Self.A, Self.B],
        Fork[Self.A, Self.B, Self.C],
        BindLeftNoun[Self.ValueA, Self.B],
        BindRightNoun[Self.A, Self.ValueB],
        ConstantNoun[Self.ValueA],
        Right,  # MONAD
        Right,  # DYAD
        Equal,
        Unequal,
        Less,
        Greater,
        LessEqual,
        GreaterEqual,
        MatchHalve,
        Complement,
        Or,
        And,
        FloorMin,
        CeilingMax,
        MagnitudeResidue,
        Power,
        Logarithm,
        Circle,
        BondVerbs[Self.A, Self.B],
        Reflex[Self.A],
        ShapeReshape,
        Iota,
        RavelAppend,
        Stitch,
        Laminate,
        Gather,
        Head,
        Tail,
        Drop,
        Curtail,
        ReverseRotate,
        Transpose,
        Rank[
            Self.A,
            Self.ast.rank_value(Self.rank_operand, 0),
            Self.ast.rank_value(Self.rank_operand, 1),
            Self.ast.rank_value(Self.rank_operand, 2),
        ],
        Prefix[Self.A],
        Suffix[Self.A],
        Dot[Self.A, Self.B],
        Repeat[Self.A, Self.repeat_count],
        Right,  # NAME
        Diagonal,
        Matmul,
        Solve,
        NumpyVerb[Kind.NUMPY_ADD],
        NumpyVerb[Kind.NUMPY_DIFF, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_SUM, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_SUBTRACT],
        NumpyVerb[Kind.NUMPY_MULTIPLY],
        NumpyVerb[Kind.NUMPY_DIVIDE],
        NumpyVerb[Kind.NUMPY_CUMSUM, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_CUMPROD, Self.has_axis, Self.axis],
        UnaryRegistry.words[Self.unary_index],
        NumpyVerb[Kind.NUMPY_MEAN, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_PROD, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_VAR, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_STD, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_MIN, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_MAX, Self.has_axis, Self.axis],
        _AxisReduction[REDUCTIONS[Self.reduction], Self.has_axis, Self.axis],
        _PredicateWord[PREDICATES[Self.predicate]],
        NumpyVerb[Kind.NUMPY_FLIP, Self.has_axis, Self.axis],
        _ScientificDyadWord[SCIENTIFIC_DYADS[Self.entropy_dyad]],
        NumpyVerb[Kind.NUMPY_SORT, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_ARGSORT, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_AVERAGE, Self.has_axis, Self.axis],
        NumpyVerb[Kind.SCIPY_SPECIAL_LOGSUMEXP, Self.has_axis, Self.axis],
        NumpyVerb[Kind.SCIPY_SPECIAL_SOFTMAX, Self.has_axis, Self.axis],
        NumpyVerb[Kind.SCIPY_SPECIAL_LOG_SOFTMAX, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_CONVOLVE],
        NumpyVerb[Kind.NUMPY_CORRELATE],
        NumpyVerb[Kind.NUMPY_GRADIENT],
        NumpyVerb[Kind.NUMPY_SEARCHSORTED],
        NumpyVerb[Kind.NUMPY_FLIPUD],
        NumpyVerb[Kind.NUMPY_FLIPLR],
        NumpyVerb[Kind.NUMPY_TRANSPOSE],
        NumpyVerb[Kind.NUMPY_TAKE],
        NumpyVerb[Kind.SCIPY_INTEGRATE_SIMPSON, Self.has_axis, Self.axis],
        NumpyVerb[Kind.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_TAKE_ALONG_AXIS, Self.has_axis, Self.axis],
        NumpyVerb[Kind.NUMPY_TRAPEZOID, Self.has_axis, Self.axis],
        NumpyVerb[Kind.SCIPY_INTEGRATE_TRAPEZOID, Self.has_axis, Self.axis],
        SeededFlood[Self.A, Self.B],
        Right,  # MODIFIER_PARAMETER
        Right,  # AUTHORED_MODIFIER
        ScalarDerivative[Self.A],
    ].Type

    @staticmethod
    def _finish_fold(var result: Noun) raises -> Noun:
        # Keep the original monads outside the matched segment, in execution
        # order. Their result may itself be a vector or a different dtype.
        comptime for i in range(len(Self.fold.after)):
            comptime Next = _Verb[Self.source, Self.fold.after[i], Self.session]
            result = Next.monad(result)
        return result^

    @staticmethod
    def _fold_vector(values: List[Float64]) raises -> Noun:
        comptime assert Self.fold.input == _FoldPlan.VALUES
        var total = _fold_values[Self.fold.maps, Self.fold.mean](values)
        if isnan(total):
            # Replay before applying outer verbs, which could hide a NaN.
            return Self.Implementation.monad(Noun(values))
        return Self._finish_fold(Noun(total))

    @staticmethod
    def _can_classify(y: Noun) -> Bool:
        # Comparisons can produce a valid mask from storage a classifier
        # rejects, including comparisons inside an expanded fork.
        comptime if Self.recipe >= 0:
            comptime if _RECIPES[Self.recipe].uses_float_sign():
                # The written copysign accepts only Float64, including when
                # a truth reduction consumes this recipe's Boolean result.
                if not y.is_float64():
                    return False
            try:
                _validate_predicate_input(y)
            except:
                return False
        return True

    @staticmethod
    def _evaluate_body[body: StringSlice[ImmStaticOrigin]](y: Noun) raises -> Noun:
        comptime syntax = _Syntax[body].ast
        comptime assert syntax.error == "", syntax.error
        comptime assert syntax.part == Part.VERB
        comptime assert not syntax.nodes[syntax.root].bad_monad
        comptime assert _ordered_body(syntax, Self.definition), "forward reference in definition"
        # Only reduction leaves consume the axis. Both arms of ptp
        # therefore see the same axis without rewriting the source.
        comptime axis = Optional[Int](Self.axis) if Self.has_axis else Optional[Int](None)
        comptime Body = _Verb[body, syntax.root, False, False, axis]
        comptime if Self.current.kind in (
            Kind.MINUS, Kind.SQUARE, Kind.DOUBLE, Kind.GREATER_EQUAL, Kind.LESS_EQUAL,
            Kind.NUMPY_DIFF,
        ):
            # Restore the name's overflow behavior. numpy.diff wraps Int64,
            # while other names report the first failing atom in their own terms.
            try:
                return Body.monad(y)
            except:
                return Self._generic_monad(y)
        else:
            return Body.monad(y)

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        comptime n = Self.current
        comptime ast = Self.ast
        comptime if Self.definition >= 0:
            # Execute the body separately. The named word still supplies its
            # public ranks, source location, description and dyad diagnostic.
            comptime entry = _BODIES[Self.definition]
            # Preserve each word's input domain and order of diagnostics.
            comptime if n.kind == Kind.SCIENTIFIC_PREDICATE:
                _validate_predicate_input(y)
            elif n.kind == Kind.SCIENTIFIC_UNARY:
                UnaryRegistry.words[Self.unary_index].validate_input(y)
                comptime if entry.word == _LOG_EXPIT.word:
                    # Subtracting a NaN can select a different payload or sign.
                    if _has_nan(y):
                        return Self._generic_monad(y)
            elif n.kind in (Kind.NUMPY_MEAN, Kind.NUMPY_VAR):
                _validate_float64(y)
                # Empty mean supplies a quiet NaN while variance divides by
                # zero. Only variance needs to inspect the deviations' inputs.
                if y.length() == 0:
                    return Self._generic_monad(y)
                comptime if n.kind == Kind.NUMPY_VAR:
                    if not _all_finite(y):
                        return Self._generic_monad(y)
            elif n.kind == Kind.NUMPY_TRAPEZOID:
                _validate_trapezoid_input(y)
                # Scalars lack an integration axis. Empty frames may have an
                # enormous cell prototype. Preserve native nonfinite handling.
                if y.is_scalar() or y.length() == 0 or not _all_finite(y):
                    return Self._generic_monad(y)
            elif n.kind == Kind.NUMPY_DIFF:
                _validate_diff_input(y)
                # Rank can materialize a huge prototype even with no rows.
                if y.length() == 0:
                    return Self._generic_monad(y)
            elif n.kind == Kind.NUMPY_MIN:
                _validate_float64(y)
                # Preserve the no-identity error and first-NaN handling,
                # including the unchanged bits of a singleton signaling NaN.
                if y.length() == 0 or _has_nan(y):
                    return Self._generic_monad(y)
            elif n.kind == Kind.NUMPY_MAX:
                _validate_float64(y)
            elif n.kind == Kind.SCIENTIFIC_REDUCTION:
                comptime if REDUCTIONS[Self.reduction].truth_kind:
                    _validate_truth_input(y)
                else:
                    _validate_float64(y)
                    comptime if entry.word == "numpy.nanmin":
                        # Keep the native empty-lane error and exception flags.
                        # The ordinary minimum can stop at an earlier quiet NaN.
                        if y.length() == 0 or _has_signaling_nan(y):
                            return Self._generic_monad(y)
            elif n.kind in (Kind.NUMPY_TRANSPOSE, Kind.NUMPY_FLIP, Kind.NUMPY_FLIPUD, Kind.NUMPY_FLIPLR):
                _validate_permutation(y)
                comptime if n.kind in (Kind.NUMPY_FLIPUD, Kind.NUMPY_FLIPLR):
                    _ = _axis(y.rank, 0 if n.kind == Kind.NUMPY_FLIPUD else 1)
                    # An empty frame can still have a huge cell prototype.
                    if y.length() < 2:
                        return y.copy()
            elif n.kind == Kind.IOTA:
                # Keep the public rank driver and tolerant control conversion.
                if y.rank > VECTOR_RANK:
                    return Self._generic_monad(y)
                var extents = _control(y, "iota")
                if not _fits_iota_fold(extents):
                    return Self._generic_monad(y)
                return Self._evaluate_body[entry.phrase](Noun(extents^))
            elif entry.ordinary:
                comptime if n.kind == Kind.REVERSE_ROTATE:
                    if not _fits_reverse_indices(y.length()):
                        return Self._generic_monad(y)
                elif n.kind == Kind.TRANSPOSE:
                    # Identity permutations copy even the inactive scalar slots.
                    if y.rank <= VECTOR_RANK or not _fits_transpose_grid(y.length()):
                        return Self._generic_monad(y)
                elif n.kind == Kind.STITCH:
                    # The tail can contain a zero to the left of a product
                    # that overflows before the right fold reaches that zero.
                    if y.length() == 0:
                        return Self._generic_monad(y)
                # Preserve the native behavior of malformed public storage.
                try:
                    _validate_owned(y)
                except:
                    return Self._generic_monad(y)
            comptime if entry.word == "sign" or entry.word == "numpy.sign":
                # Ordered comparisons in the native words can signal. The
                # phrase's bit-aware comparisons deliberately skip NaNs.
                if y.is_float64() and _has_signaling_nan(y):
                    return Self._generic_monad(y)
            comptime if entry.boolean_phrase:
                comptime assert Bool(entry.integral_phrase), "Bool overrides need an integral definition"
                if y.is_bool():
                    return Self._evaluate_body[entry.boolean_phrase.value()](y)
            comptime if entry.integral_phrase:
                if not y.is_float64():
                    return Self._evaluate_body[entry.integral_phrase.value()](y)
            var result = Self._evaluate_body[entry.phrase](y)
            comptime if n.kind in (Kind.LAMINATE, Kind.STITCH):
                # with_shape keeps the formerly active scalar slot after reshaping.
                if y.is_scalar():
                    if y.is_int():
                        result.int_value = y.int_value
                    elif y.is_float64():
                        result.float_value = y.float_value
                    else:
                        result.bool_value = y.bool_value
            return result^
        elif _is_sum(ast, Self.node):
            if y.is_vector() and y.is_float64():
                comptime if Self.optimize:
                    return _native_vector_sum(y)
                else:
                    # Native addition inside each reference pair alone
                    # cannot guarantee the loop's NaN operand order.
                    if _has_nan(y):
                        return _native_vector_sum(y)
            return Self._generic_monad(y)
        elif not Self.optimize:
            return Self._generic_monad(y)
        elif Self.recipe >= 0:
            comptime entry = _RECIPES[Self.recipe]
            comptime predicate = _recipe_predicate(Self.recipe)
            comptime if predicate >= 0:
                comptime if n.kind == Kind.REFLEX:
                    # The written scalar comparison already has both arguments.
                    if y.is_scalar():
                        return Self._generic_monad(y)
                if not Self._can_classify(y):
                    return Self._generic_monad(y)
                return _PredicateWord[PREDICATES[predicate]].monad(y)
            elif entry.target_kind() in (Kind.NUMPY_MEAN, Kind.NUMPY_VAR):
                # An integer ratio is valid even though numpy.mean rejects it.
                # Both means use the same pairwise sum and positive divisor,
                # even for infinities and NaNs. Only variance forms deviations.
                if y.is_float64() and y.length() > 0:
                    comptime if entry.target_kind() == Kind.NUMPY_VAR:
                        if not _all_finite(y):
                            return Self._generic_monad(y)
                    try:
                        return NumpyVerb[entry.target_kind()].monad(y)
                    except:
                        # Keep the first error of the original phrase.
                        pass
                return Self._generic_monad(y)
            elif entry.target_kind() == Kind.NUMPY_MIN:
                # The two strict folds give native minimum only on nonempty
                # Float64 inputs without NaNs. Ravel may normalize bad shapes.
                if y.is_float64() and y.length() > 0 and not _has_nan(y):
                    try:
                        return NumpyVerb[Kind.NUMPY_MIN].monad(y)
                    except:
                        pass
                return Self._generic_monad(y)
            elif entry.target_kind() == Kind.NUMPY_MAX:
                # Bool fails at negation, before the Float64 reduction.
                if not y.is_float64():
                    return Self._generic_monad(y)
                comptime axis = _recipe_axis(ast, Self.node)
                return NumpyVerb[Kind.NUMPY_MAX, Bool(axis), axis.value() if axis else 0].monad(y)
            elif entry.target_kind() == Kind.SCIENTIFIC_REDUCTION:
                comptime index = reduction_index(scientific_name(String(entry.word)))
                comptime assert index >= 0
                comptime axis = _recipe_axis(ast, Self.node)
                comptime kernel = REDUCTIONS[index].kernel
                comptime if entry.whole_input_only:
                    comptime assert not axis
                    comptime if entry.word == "numpy.nanmin":
                        # The written minimum can stop before a signaling NaN.
                        if not y.is_float64() or y.length() == 0 or _has_signaling_nan(y):
                            return Self._generic_monad(y)
                    else:
                        comptime assert Bool(REDUCTIONS[index].truth_kind)
                    # Ravel can discard dimensions that the native kernel
                    # rejects. Preserve the written result or diagnostic.
                    try:
                        return kernel(y, axis, keepdims=False)
                    except:
                        return Self._generic_monad(y)
                elif REDUCTIONS[index].truth_kind:
                    # The innermost logical_not checks shape before storage.
                    _validate_predicate_input(y)
                    comptime if axis and REDUCTIONS[index].truth_kind.value() == _Truth.COUNT:
                        if not _can_count_mask_axis(y):
                            return Self._generic_monad(y)
                else:
                    comptime if entry.word == "numpy.ptp":
                        comptime assert Self.A.current.kind == Kind.NUMPY_MAX
                        comptime assert Self.C.current.kind == Kind.NUMPY_MIN
                    else:
                        comptime assert entry.word == "numpy.nanmax"
                    if not y.is_float64():
                        return Self._generic_monad(y)
                return kernel(y, axis, keepdims=False)
            elif entry.target_kind() == Kind.NUMPY_DIFF:
                # Ordinary minus must still check integer overflow. Only
                # unequal preserves the Bool result for a change mask.
                comptime op = entry.difference_op()
                comptime assert op in (Kind.MINUS, Kind.UNEQUAL, Kind.NUMPY_SUBTRACT)
                var allowed = (op == Kind.UNEQUAL and y.is_bool()) or (
                    op != Kind.UNEQUAL and y.is_float64()
                ) or (op == Kind.NUMPY_SUBTRACT and y.is_int())
                if allowed and y.rank > 0 and y.length() > 0:
                    try:
                        return NumpyVerb[Kind.NUMPY_DIFF].monad(y)
                    except:
                        # A rank cell can normalize storage the kernel rejects.
                        pass
                return Self._generic_monad(y)
            elif entry.uses_integer_atoms():
                # Leave room for the appended Int64 identity. Floating folds
                # can observe the seed and the order of accumulation.
                if (y.is_int() or y.is_bool()) and y.length() < Int.MAX // size_of[Int]():
                    try:
                        return NumpyVerb[entry.target_kind()].monad(y)
                    except:
                        # Ravel can normalize storage the native kernel rejects.
                        pass
                return Self._generic_monad(y)
            elif entry.target_kind() == Kind.RAVEL_APPEND:
                # Adding a leading 1 preserves every atom. Itemize also
                # checks the shape and copies scalar storage differently.
                if not y.is_scalar():
                    try:
                        _validate_owned(y)
                        return RavelAppend.monad(y)
                    except:
                        pass
                return Self._generic_monad(y)
            elif entry.target_kind() in (Kind.HEAD, Kind.TAIL):
                # Native scalar selection copies without checking storage.
                # The written take also checks the count before negative ranks.
                try:
                    _validate_owned(y)
                except:
                    return Self._generic_monad(y)
                comptime if entry.target_kind() == Kind.HEAD:
                    return Head.monad(y)
                else:
                    return Tail.monad(y)
            elif entry.target_kind() == Kind.REVERSE_ROTATE:
                if _fits_reverse_indices(y.length()):
                    try:
                        _validate_owned(y)
                        return ReverseRotate.monad(y)
                    except:
                        pass
                return Self._generic_monad(y)
            elif entry.target_kind() == Kind.IOTA:
                # The written fold ravels frames, and does not normalize
                # Bool or Float64 controls before constructing the digits.
                if y.is_int() and y.rank <= VECTOR_RANK:
                    try:
                        _validate_int64(y)
                        if _fits_iota_fold[False](_control(y, "iota")):
                            return Iota.monad(y)
                    except:
                        pass
                return Self._generic_monad(y)
            elif entry.target_kind() == Kind.TRANSPOSE:
                # Native identity copies preserve slots that gather rebuilds.
                # Empty grids can fail before encountering the zero width.
                if y.rank > VECTOR_RANK and _fits_transpose_grid(y.length()):
                    try:
                        return Transpose.monad(y)
                    except:
                        pass
                return Self._generic_monad(y)
            elif entry.target_kind() == Kind.NUMPY_FLIP:
                # Ravel and reshape admit shapes beyond NumPy's layout limits.
                try:
                    return NumpyVerb[Kind.NUMPY_FLIP].monad(y)
                except:
                    return Self._generic_monad(y)
            elif entry.uses_panels():
                comptime target = entry.target_kind()
                comptime if Self.current.kind == Kind.RANK:
                    comptime assert target == Kind.NUMPY_TRAPEZOID
                    # Rank isolates each row. An unranked fork pairs leading
                    # items instead, so its vector guard must stay separate.
                    if y.is_float64() and y.rank > 0 and y.length() > 0 and _all_finite(y):
                        try:
                            return NumpyVerb[target].monad(y)
                        except:
                            # Preserve the phrase's own layout rules and errors.
                            pass
                else:
                    if _panel_input(y, target == Kind.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID):
                        return NumpyVerb[target].monad(y)
                return Self._generic_monad(y)
            elif entry.target_kind() == Kind.NUMPY_STD:
                comptime assert Self.B.current.kind == Kind.NUMPY_VAR
                if y.is_float64():
                    return NumpyVerb[Kind.NUMPY_STD, Self.B.has_axis, Self.B.axis].monad(y)
                return Self._generic_monad(y)
            else:
                comptime unary = UnaryRegistry.index(scientific_name(String(entry.word)))
                comptime assert unary >= 0 and entry.target_kind() == Kind.SCIENTIFIC_UNARY
                # Both integer magnitude phrases widen Bool. On Float64 the
                # table rejects the input and multiplication by sign keeps -0.
                comptime admits_int = entry.int64_only or entry.wraps_square()
                comptime if entry.word == _LOG_EXPIT.word:
                    # In this direction keep the written NaN subtraction.
                    if y.is_float64() and _has_nan(y):
                        return Self._generic_monad(y)
                if (not entry.int64_only and y.is_float64()) or (admits_int and y.is_int()):
                    try:
                        return UnaryRegistry.words[unary].monad(y)
                    except:
                        # Bound arithmetic can normalize extra storage.
                        pass
                return Self._generic_monad(y)
        elif n.kind == Kind.REFLEX and _fold_map(ast, Self.node):
            # Checked integers must keep the dyad's overflow diagnostic.
            # Leave incomplete shape metadata to the original agreement check.
            if y.is_float64() and (y.is_scalar() or y.is_vector() or len(y._dimensions) == y.rank):
                comptime mapped = _fold_map(ast, Self.node).value()
                comptime if mapped == Kind.SQUARE:
                    return Squared.monad(y)
                elif mapped == Kind.DOUBLE:
                    return Doubled.monad(y)
        elif len(Self.adjacent_terms) > 0:
            if (y.is_vector() and y.is_float64() and y.length() >= 2
                and len(y._dimensions) == 0 and len(y.int_values) == 0 and len(y.bool_values) == 0):
                comptime Map = _Verb[Self.source, Self.adjacent_terms[0], Self.session, Self.optimize].Implementation
                comptime Pair = _Verb[Self.source, Self.adjacent_terms[1], Self.session, Self.optimize].Implementation
                var total = _adjacent_sum[Map, Pair](y)
                # Replay the original schedule when a NaN payload may be observable.
                if not isnan(total):
                    return Noun(total)
        elif Self.Region.supported:
            if Self.Region.accepts(y):
                return Self.Region.run(y)
        elif n.kind == Kind.SUFFIX and _is_sum(ast, n.a):
            if y.is_vector() and y.is_float64():
                var sums = _suffix_sum(y)
                # A NaN anywhere propagates to the first suffix. The generic
                # fold determines payload selection when two NaNs meet.
                if sums.length() == 0 or not isnan(sums.float_values[0]):
                    return sums^
                return Suffix[Insert[Plus]].monad(y)
        elif _composed_truth_kind(ast, Self.node):
            comptime kind = _composed_truth_kind(ast, Self.node).value()
            comptime producer = (_recipe_predicate(Self.B.recipe)
                                 if Self.B.recipe >= 0 else Self.B.predicate)
            comptime predicate = PREDICATES[producer].classifier
            comptime consumer = Self.A
            if not Self.B._can_classify(y):
                return Self._generic_monad(y)
            comptime if consumer.has_axis:
                comptime if consumer.current.kind == Kind.NUMPY_SUM:
                    if not _can_count_mask_axis(y):
                        return Self._generic_monad(y)
                if _supports_truth_axis[predicate](y, consumer.axis):
                    return _mapped_numpy_truth[predicate, kind, consumer.axis](y)
            else:
                return _mapped_numpy_truth[predicate, kind](y)
        elif Self.fold.input == _FoldPlan.PAIRWISE:
            comptime producer = _mapped_numpy_producer(ast, Self.fold.producer)
            var value = _mapped_numpy_sum[Self.fold.mean, producer, Self.fold.maps](y)
            if value:
                return Self._finish_fold(Noun(value.value()))
        elif Self.fold.input == _FoldPlan.VALUES:
            if y.is_vector() and y.is_float64():
                return Self._fold_vector(y.float_values)
        elif Self.fold.input == _FoldPlan.CENTERED:
            if y.is_vector() and y.is_float64():
                comptime Mean = Fork[Insert[Plus], Divide, Tally]
                var average = Mean.monad(y)
                var total = _reduce_map[Self.fold.maps, True, Self.fold.mean](y, average)
                if not isnan(total.float_value):
                    return Self._finish_fold(total^)
        return Self._generic_monad(y)

    @staticmethod
    def _generic_monad(y: Noun) raises -> Noun:
        comptime if Self.current.role == WordRole.MULTIPLY:
            return Times.dyad(Noun(1), y)
        return Self.Implementation.monad(y)

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        comptime n = Self.current
        comptime ast = Self.ast
        comptime if Self.dyadic_definition >= 0:
            comptime entry = _BODIES[Self.dyadic_definition]
            comptime root = _dyadic_root[entry.phrase, Self.dyadic_definition]()
            comptime Body = _Verb[entry.phrase, root, False, False]
            comptime if entry.paired_bits():
                # An empty result never inspects an unpaired scalar.
                return _BooleanBody[Body].dyad(x, y)
            elif n.kind in (Kind.PLUS, Kind.CEILING_MAX):
                comptime integral = entry.integral_phrase.value()
                comptime ints = _dyadic_root[integral, Self.dyadic_definition]()
                comptime Integers = _Verb[integral, ints, False, False]
                comptime if n.kind == Kind.CEILING_MAX:
                    comptime mask = entry.boolean_phrase.value()
                    comptime bits = _dyadic_root[mask, Self.dyadic_definition]()
                    comptime Masks = _Verb[mask, bits, False, False]
                    return _MaximumBody[Body, Integers, Masks].dyad(x, y)
                else:
                    # Use the same agreement and promotion as native addition.
                    # In particular, a mixed pair converts Int.MIN before negation.
                    return _numeric_dyad[_add_integer[Integers], _add_float[Body]](
                        x, y, "Plus dyad", "addition",
                    )
            elif n.kind == Kind.NUMPY_DIVIDE:
                return _broadcast[Body](x, y)
            elif n.kind in (Kind.NUMPY_ADD, Kind.NUMPY_SUBTRACT, Kind.NUMPY_MULTIPLY):
                # Broadcast first. Ordinary arithmetic uses leading agreement
                # and would widen two masks instead of combining their bits.
                comptime if entry.boolean_phrase:
                    comptime assert entry.integral_phrase.value() == entry.phrase
                    comptime mask = entry.boolean_phrase.value()
                    comptime bits = _dyadic_root[mask, Self.dyadic_definition]()
                    comptime Masks = _Verb[mask, bits, False, False]
                    if x.is_bool() and y.is_bool():
                        return _boolean_broadcast[_boolean_pair[Masks]](x, y)
                if x.is_float64() or y.is_float64():
                    return _numeric_broadcast[Body, _integer_pair[Body]](x, y)
                try:
                    return _numeric_broadcast[Body, _integer_pair[Body]](x, y)
                except:
                    # Even a mixed mask/integer sum or difference can overflow.
                    # Retry the original inputs so every pair wraps together.
                    return Self.Implementation.dyad(x, y)
            elif n.kind == Kind.NUMPY_TAKE:
                # Flat output has the index shape and at most its byte width.
                # Gather accepts more controls and reports different bounds errors.
                _ = _take_shapes(x, y, NumpyTakeMode.RAISE)
                try:
                    return Body.dyad(x, y)
                except:
                    return Self.Implementation.dyad(x, y)
            elif n.kind == Kind.SCIENTIFIC_DYAD:
                # A fork can read the right noun first. The public broadcast
                # kernel always checks the left buffer before the right.
                comptime assert entry.word == "numpy.maximum" or entry.word == "numpy.minimum"
                _validate_float64(x)
                _validate_float64(y)
                comptime if entry.word == "numpy.minimum":
                    # A pair reduction stops at a left NaN. Native minimum
                    # can still signal on a right sNaN, even with a quiet left.
                    if _has_signaling_nan(y):
                        return Self.Implementation.dyad(x, y)
            elif n.kind == Kind.DROP:
                if x.rank > VECTOR_RANK:
                    return rank_dyad[Self](x, y, VECTOR_RANK, y.rank)
                # Share public count conversion, including infinities and
                # the order of diagnostics. The body works on an Int64 list.
                try:
                    _validate_owned(x)
                    _validate_owned(y)
                except:
                    return Self.Implementation.dyad(x, y)
                return Body.dyad(Noun(_slice_counts(x, y)), y)
            elif n.kind in (Kind.STITCH, Kind.LAMINATE):
                if not _join_input[n.kind](x, y):
                    return Self.Implementation.dyad(x, y)
            elif n.kind in (Kind.EQUAL, Kind.GREATER, Kind.GREATER_EQUAL):
                # The body can swap operands. Keep the written order for invalid
                # storage and for any agreement diagnostics.
                try:
                    _validate_owned(x)
                    _validate_owned(y)
                    return Body.dyad(x, y)
                except:
                    return Self.Implementation.dyad(x, y)
            return Body.dyad(x, y)
        elif not Self.optimize:
            return Self.Implementation.dyad(x, y)
        elif Self.dyadic_recipe >= 0:
            comptime entry = _RECIPES[Self.dyadic_recipe]
            comptime target = entry.target_kind()
            comptime if target == Kind.NUMPY_SEARCHSORTED:
                if _insertion_input(x, y):
                    return NumpyVerb[target].dyad(x, y)
            elif target == Kind.PLUS:
                try:
                    _validate_owned(x)
                    _validate_owned(y)
                    comptime if entry.reflects_integers():
                        if not x.is_float64() and not y.is_float64():
                            return Plus.dyad(x, y)
                    else:
                        # The written fork negates the right argument before
                        # promotion. An integer right argument can overflow.
                        if y.is_float64() and _all_finite(y) and (not x.is_float64() or _all_finite(x)):
                            # Leading and trailing agreement coincide on
                            # identical shapes and scalar extension.
                            # Skip broadcast setup when there is no array work.
                            if (x.is_float64() and x.length() and y.length()
                                    and not (x.is_scalar() and y.is_scalar())
                                    and (x.is_scalar() or y.is_scalar() or x.same_shape(y))):
                                return numpy_add(x, y)
                            return Plus.dyad(x, y)
                except:
                    # Preserve the written subtraction's first error.
                    pass
            elif target == Kind.EQUAL:
                # The fork also checks each argument against both infinities.
                # Preserve its evaluation order on bad storage or shapes.
                try:
                    _validate_owned(x)
                    _validate_owned(y)
                    return Equal.dyad(x, y)
                except:
                    pass
            elif target == Kind.TALLY:
                comptime assert entry.word == "copy"
                if _copy_input(x, y):
                    try:
                        return Tally.dyad(x, y)
                    except:
                        pass
            elif target == Kind.STITCH:
                # Two atoms have no frame. Rank already calls append directly.
                if x.is_scalar() and y.is_scalar():
                    return Self.Implementation.dyad(x, y)
                if _join_input[target](x, y):
                    return Stitch.dyad(x, y)
            elif target == Kind.LAMINATE:
                if _join_input[target](x, y):
                    return Laminate.dyad(x, y)
            elif target == Kind.NUMPY_TAKE:
                if y.is_int():
                    # Gather also accepts Boolean and some floating controls.
                    # Keep its own diagnostics for invalid positions.
                    try:
                        return NumpyVerb[target].dyad(x, y)
                    except:
                        pass
            else:
                comptime assert target == Kind.SCIENTIFIC_DYAD
                comptime assert entry.word == "numpy.maximum" or entry.word == "numpy.minimum"
                comptime index = dyad_index(scientific_name(String(entry.word)))
                comptime assert index >= 0
                # The written pair reduction can skip a signaling right NaN
                # after a left NaN. Keep its exception flags in that case.
                if (x.is_float64() and y.is_float64()
                        and (entry.word != "numpy.minimum" or not _has_signaling_nan(y))):
                    # The kernel checks both buffers and the broadcast shape.
                    # On failure let the original tree report its own error.
                    try:
                        return _ScientificDyadWord[SCIENTIFIC_DYADS[index]].dyad(x, y)
                    except:
                        pass
        elif _is_window_product(ast, Self.node):
            return _window_product[Self.Implementation, ast.nodes[n.c].kind != Kind.LEFT](x, y)
        elif n.kind == Kind.COMPOSE and ast.nodes[n.a].kind == Kind.DIAGONAL and _is_sum_product(ast, n.b):
            return diagonal_dot(x, y)
        elif Self.fold.input == _FoldPlan.DIFFERENCE:
            if (
                x.is_vector() and x.is_float64() and y.is_float64()
                and (y.is_scalar() or (y.is_vector() and x.length() == y.length()))
            ):
                var total = _reduce_map[Self.fold.maps, True, Self.fold.mean](x, y)
                if not isnan(total.float_value):
                    return Self._finish_fold(total^)
        elif n.kind == Kind.COMPOSE and _is_sum(ast, n.a) and _is_pair_mean(ast, n.b):
            if x.is_scalar() and x.is_int() and x.as_int() == 2 and y.is_float64() and y.is_vector():
                var total = _sum_pair_means(y)
                if not isnan(total.float_value):
                    return total^
        return Self.Implementation.dyad(x, y)

    @staticmethod
    def has_float64_monad() -> Bool:
        return Self.Implementation.has_float64_monad()

    @staticmethod
    def float64_monad(value: Float64) raises -> Float64:
        comptime if Self.definition >= 0 and Self.Implementation.has_float64_monad():
            return Self.monad(Noun(value)).as_float()
        elif Self.current.role == WordRole.MULTIPLY:
            return Times.float64_dyad(1.0, value)
        return Self.Implementation.float64_monad(value)

    @staticmethod
    def has_float64_dyad() -> Bool:
        return Self.Implementation.has_float64_dyad()

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        comptime if Self.dyadic_definition >= 0 and Self.Implementation.has_float64_dyad():
            return Self.dyad(Noun(left), Noun(right)).as_float()
        return Self.Implementation.float64_dyad(left, right)

    @staticmethod
    def describe() -> String:
        comptime name = Self.ast.name_at(Self.current.position)
        comptime scientific = (
            Self.current.kind.accepts_axis()
            or Self.current.kind == Kind.SCIENTIFIC_UNARY
            or Self.current.kind == Kind.SCIENTIFIC_PREDICATE
            or Self.current.kind == Kind.SCIENTIFIC_DYAD
            or Self.current.kind == Kind.NUMPY_ADD
            or Self.current.kind == Kind.NUMPY_SUBTRACT
            or Self.current.kind == Kind.NUMPY_MULTIPLY
            or Self.current.kind == Kind.NUMPY_DIVIDE
            or Self.current.kind == Kind.NUMPY_CONVOLVE
            or Self.current.kind == Kind.NUMPY_CORRELATE
            or Self.current.kind == Kind.NUMPY_GRADIENT
            or Self.current.kind == Kind.NUMPY_SEARCHSORTED
            or Self.current.kind == Kind.NUMPY_FLIPUD
            or Self.current.kind == Kind.NUMPY_FLIPLR
            or Self.current.kind == Kind.NUMPY_TRANSPOSE
            or Self.current.kind == Kind.NUMPY_TAKE
        )
        comptime if Self.current.role != WordRole.SHARED:
            return name
        elif scientific and scientific_name(name) != name:
            var description = name
            comptime if Self.has_axis:
                description += " axis " + String(Self.axis).replace("-", "_")
            return description^
        else:
            return Self.Implementation.describe()

    @staticmethod
    def monad_rank() -> Int:
        return Self.Implementation.monad_rank()

    @staticmethod
    def left_rank() -> Int:
        return Self.Implementation.left_rank()

    @staticmethod
    def right_rank() -> Int:
        return Self.Implementation.right_rank()

    @staticmethod
    def monad_cell_rank(noun_rank: Int) -> Int:
        return Self.Implementation.monad_cell_rank(noun_rank)

    @staticmethod
    def left_cell_rank(noun_rank: Int) -> Int:
        return Self.Implementation.left_cell_rank(noun_rank)

    @staticmethod
    def right_cell_rank(noun_rank: Int) -> Int:
        return Self.Implementation.right_cell_rank(noun_rank)

    @staticmethod
    def insert_identity(dtype: NounDType) raises -> Noun:
        return Self.Implementation.insert_identity(dtype)


struct Expr[source: StringLiteral, optimize: Bool = True]:
    """One bounded literal phrase: a verb or a noun-producing sentence.

    Use monad/dyad with explicit Nouns, or value for a complete sentence.
    apply/map/reduce are Float64 convenience consumers with checked result rank.
    map_owned/reduce_owned accept a transferred Float64 list.
    Set optimize=False to evaluate the original tree recursively, using the
    registered bodies of named words without lowering or selection.
    """
    comptime ast = _Syntax[Self.source].ast

    @staticmethod
    def describe() -> String:
        comptime if Self.ast.error != "":
            comptime assert False, Self.ast.error
            return ""
        elif Self.ast.part == Part.NOUN:
            return _Value[Self.source, Self.ast.root, False, False].describe()
        else:
            return _Verb[Self.source, Self.ast.root, False, False].describe()

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        comptime if Self.ast.error != "":
            comptime assert False, Self.ast.error
            return y.copy()
        elif Self.ast.part != Part.VERB:
            comptime assert False, "Mojj consumer: monad requires a verb; use value for a noun sentence"
            return y.copy()
        else:
            comptime bad = Self.ast.nodes[Self.ast.root].bad_monad
            comptime if bad != 0:
                raise Error(comptime (Self.ast.argument_error(bad)))
            return _Verb[Self.source, Self.ast.root, False, Self.optimize].monad(y)

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        comptime if Self.ast.error != "":
            comptime assert False, Self.ast.error
            return y.copy()
        elif Self.ast.part != Part.VERB:
            comptime assert False, "Mojj consumer: dyad requires a verb; use value for a noun sentence"
            return y.copy()
        else:
            comptime bad = Self.ast.nodes[Self.ast.root].bad_dyad
            comptime if bad != 0:
                raise Error(comptime (Self.ast.argument_error(bad)))
            return _Verb[Self.source, Self.ast.root, False, Self.optimize].dyad(x, y)

    @staticmethod
    def value() raises -> Noun:
        comptime if Self.ast.error != "":
            comptime assert False, Self.ast.error
            return Noun(0)
        elif Self.ast.part != Part.NOUN:
            comptime assert False, "Mojj consumer: value requires a noun sentence; use monad or dyad for a verb"
            return Noun(0)
        else:
            return _Value[Self.source, Self.ast.root, False, Self.optimize].value()

    @staticmethod
    def apply(x: Float64) raises -> Float64:
        return Self.monad(Noun(x)).as_float()

    @staticmethod
    def map(data: List[Float64]) raises -> List[Float64]:
        return Self._map(Noun(data))

    @staticmethod
    def map_owned(var data: List[Float64]) raises -> List[Float64]:
        """Map a transferred Float64 list without copying it on entry."""
        comptime if Self.optimize and Self.ast.error == "" and Self.ast.part == Part.VERB:
            comptime kind = Self.ast.nodes[Self.ast.root].kind
            comptime if kind == Kind.LEFT or kind == Kind.RIGHT:
                return data^
        return Self._map(Noun.from_owned_float64(data^))

    @staticmethod
    def _map(data: Noun) raises -> List[Float64]:
        var result = Self.monad(data)
        if not result.is_vector():
            raise Error("Expr.map requires a vector result")
        if result.dtype == NounDType.FLOAT64:
            var values = result.float_values^
            result.float_values = List[Float64]()
            return values^
        return result.as_floats()

    @staticmethod
    def reduce(data: List[Float64]) raises -> Float64:
        """Borrow the list directly for a recognized mapped reduction."""
        comptime if Self.optimize and Self.ast.error == "" and Self.ast.part == Part.VERB:
            comptime V = _Verb[Self.source, Self.ast.root, False, Self.optimize]
            comptime if V.fold.input == _FoldPlan.VALUES:
                return V._fold_vector(data).as_float()
        return Self.monad(Noun(data)).as_float()

    @staticmethod
    def reduce_owned(var data: List[Float64]) raises -> Float64:
        """Reduce a transferred Float64 list without copying it on entry."""
        return Self.monad(Noun.from_owned_float64(data^)).as_float()


# Infer the element type before selecting a Noun constructor so bracket
# literals such as [2, 4] resolve as vectors of their native Mojo type.
def jj[T: Copyable, //](x: T) -> Noun where T == Int or T == Float64 or T == Bool:
    """Wrap a Mojo numeric or Boolean scalar as a noun."""
    comptime if T == Int:
        return Noun(rebind[Int](x))
    elif T == Float64:
        return Noun(rebind[Float64](x))
    else:
        return Noun(rebind[Bool](x))


def jj[T: Copyable, //](x: List[T]) -> Noun where T == Int or T == Float64 or T == Bool:
    """Copy a Mojo list into a vector noun with the same element type."""
    comptime if T == Int:
        return Noun(rebind[List[Int]](x))
    elif T == Float64:
        return Noun(rebind[List[Float64]](x))
    else:
        return Noun(rebind[List[Bool]](x))


def jj[source: StringLiteral]() raises -> Noun:
    """Evaluate a complete noun sentence."""
    return Expr[source].value()


def jj[source: StringLiteral](y: Noun) raises -> Noun:
    """Apply the compiled verb to one noun."""
    return Expr[source].monad(y)


def jj[source: StringLiteral](x: Noun, y: Noun) raises -> Noun:
    """Apply the compiled verb to a left and a right noun."""
    return Expr[source].dyad(x, y)
