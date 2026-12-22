"""Trial adapter. Both sides own their values and validate incoming storage."""

from std.utils import Variant
from mojj._noun_storage import _validate_owned
from mojj.nouns import Noun, NounDType, SCALAR_RANK


comptime Payload = Variant[Int, Float64, Bool, List[Int], List[Float64], List[Bool]]


@fieldwise_init
struct Packed(Copyable, Movable):
    # As in Noun, vectors derive their one axis from the active list.
    var rank: Int
    var dimensions: List[Int]
    var payload: Payload

    def dtype(self) -> NounDType:
        ref p = self.payload
        if p.isa[Int]() or p.isa[List[Int]]():
            return NounDType.INT
        if p.isa[Float64]() or p.isa[List[Float64]]():
            return NounDType.FLOAT64
        return NounDType.BOOL

    def length(self) -> Int:
        ref p = self.payload
        if p.isa[List[Int]]():
            return len(p[List[Int]])
        if p.isa[List[Float64]]():
            return len(p[List[Float64]])
        if p.isa[List[Bool]]():
            return len(p[List[Bool]])
        return 1

    def unpack(self) raises -> Noun:
        ref p = self.payload
        var result: Noun
        if p.isa[Int]():
            result = Noun(p[Int])
        elif p.isa[Float64]():
            result = Noun(p[Float64])
        elif p.isa[Bool]():
            result = Noun(p[Bool])
        elif p.isa[List[Int]]():
            result = Noun(p[List[Int]])
        elif p.isa[List[Float64]]():
            result = Noun(p[List[Float64]])
        else:
            result = Noun(p[List[Bool]])
        if result.is_scalar() != (self.rank == SCALAR_RANK):
            raise Error("payload disagrees with scalar rank")
        result.rank = self.rank
        result._dimensions = self.dimensions.copy()
        _validate_owned(result)
        return result^


def pack(source: Noun) raises -> Packed:
    # Validate before copying. Noun.copy() would discard a foreign buffer.
    _validate_owned(source)
    var p: Payload
    if source.is_scalar():
        if source.is_int():
            p = Payload(source.int_value)
        elif source.is_float64():
            p = Payload(source.float_value)
        else:
            p = Payload(source.bool_value)
    elif source.is_int():
        p = Payload(source.int_values.copy())
    elif source.is_float64():
        p = Payload(source.float_values.copy())
    else:
        p = Payload(source.bool_values.copy())
    return Packed(source.rank, source._dimensions.copy(), p^)
