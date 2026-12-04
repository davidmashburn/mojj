"""Common numerical operations for the two schedulers. Nine samples per visited node."""
from dataclasses import dataclass, field


@dataclass(frozen=True)
class Interval:
    a: float
    b: float
    tol: float
    depth: int = 0

    def child(self, right):
        mid = (self.a + self.b) / 2
        return Interval(mid if right else self.a, self.b if right else mid,
                        self.tol / 2, self.depth + 1)


@dataclass
class Trace:
    visits: list = field(default_factory=list)
    leaf_depths: list = field(default_factory=list)
    capped: int = 0
    evaluations: int = 0


def vocabulary(f, depth_cap):
    trace = Trace()
    estimates = {}

    def panel(a, b):
        trace.evaluations += 3
        return ((b-a)/6) * (f(a) + 4*f((a+b)/2) + f(b))

    def settled(iv):
        trace.visits.append(iv)
        a, b = iv.a, iv.b
        mid = (a+b)/2
        coarse = panel(a, b)
        fine = panel(a, mid) + panel(mid, b)
        correction = (fine-coarse)/15
        converged = abs(correction) <= iv.tol
        if converged or iv.depth == depth_cap:
            estimates[iv] = fine + correction
            trace.leaf_depths.append(iv.depth)
            trace.capped += int(not converged)
            return True
        return False

    words = dict(settled=settled, estimate=estimates.pop,
                 left=lambda iv: iv.child(False), right=lambda iv: iv.child(True),
                 plus=lambda a, b: a+b, minus=lambda a, b: a-b)
    return words, trace
