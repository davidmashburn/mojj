"""One sales caller, using the existing dyadic copy phrase and Float64 nouns."""
import mojj as jj


def billable_rows(mask: jj.Noun, sales: jj.Noun) raises -> jj.Noun:
    if mask.rank != 1:
        raise Error("billable mask requires rank one")
    if sales.rank != 2:
        raise Error("sales rows require rank two")
    for value in mask.float_values:
        if value != 0.0 and value != 1.0:
            raise Error("billable mask requires only zero or one")
    # Copy checks that one mask entry aligns with each leading item.
    return jj.Expr["#"].dyad(mask, sales)
