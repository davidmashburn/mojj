"""Fixture exports only; descriptors and error/ownership rules reuse python/."""
from array_runtime import ArrayResult, ArrayView, _array_data, _array_storage
from native import Status, _fail, mojj_python_release_array
from mojj import Noun
from phrase import billable_rows
from std.memory.alloc import Layout, alloc


@export
def trial_billable_rows(
    views: Optional[Pointer[ArrayView, ImmutAnyOrigin]], nviews: Int,
    output: Optional[Pointer[ArrayResult, MutAnyOrigin]],
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]], capacity: Int,
) abi("C") -> Int32:
    if capacity < 0 or (capacity > 0 and not diagnostic):
        return Status.INVALID_ARGUMENT.code
    if not output or UInt(output.value()) % 8 != 0:
        return _fail(Status.INVALID_ARGUMENT, "invalid result descriptor", diagnostic, capacity)
    output.value()[] = ArrayResult(0, 0, 0, 0, 0, 0)
    if not views or nviews != 2 or UInt(views.value()) % 8 != 0:
        return _fail(Status.INVALID_ARGUMENT, "expected two aligned input descriptors", diagnostic, capacity)
    try:
        var mask = views.value()[].noun()
        var sales = views.value()[unsafe_offset=1].noun()
        var result = billable_rows(mask, sales)
        var dims = result.dims()
        var storage = _array_storage(result)
        var allocation = alloc(Layout[Noun].single())
        var owner = allocation^.unsafe_leak()
        owner.unsafe_write(result^)
        output.value()[] = ArrayResult(UInt(owner), _array_data(owner[]), 2, dims[0], dims[1], storage)
        return Status.OK.code
    except error:
        return _fail(Status.DOMAIN_ERROR, String(error), diagnostic, capacity)


@export
def trial_release(address: UInt) abi("C"):
    mojj_python_release_array(address)
