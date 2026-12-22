"""Negative compilation test. A view cannot outlive an owner move."""
import mojj as jj


def main() raises:
    var owner: List[Float64] = [1, 2, 3]
    var view = jj.StridedView(owner, 0, 3)
    var moved = owner^
    print(view[0], moved[0])
