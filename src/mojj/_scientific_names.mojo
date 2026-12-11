"""Exact phrase aliases; qualification never imports a host package."""

comptime NUMPY_SUM = "numpy.sum"
comptime SCIPY_SPECIAL_ENTR = "scipy.special.entr"


def scientific_name(name: String) -> String:
    """Select the existing operation while retaining the written source name."""
    if name == NUMPY_SUM:
        return "numpy_sum"
    if name == SCIPY_SPECIAL_ENTR:
        return "scipy_special_entr"
    return name
