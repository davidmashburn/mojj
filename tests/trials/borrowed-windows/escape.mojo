"""Negative compilation test. A returned view cannot borrow a local list."""
import mojj as jj


def escape(ref unrelated: Int) raises -> jj.StridedView[origin_of(unrelated)]:
    var owner: List[Float64] = [1, 2, 3]
    return jj.StridedView(owner, 0, 3)


def main() raises:
    var unrelated = 0
    var view = escape(unrelated)
    print(view[0])
