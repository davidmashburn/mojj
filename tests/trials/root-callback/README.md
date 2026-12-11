# SciPy root finding with a Mojj callback

The trial finds two stationary points of sine. Python prepares the first and
second derivatives once. SciPy's Newton solver then calls them directly as
its residual and derivative. The program reads the returned root, checks
convergence and evaluates the residual there.

A second solve demonstrates that a callback can reject an evaluation point
by raising an exception. The caller catches that exception and reuses the
prepared slope with a bracket around the next stationary point.

Run `python root.py` in an environment with the local [Mojj Python
package](../../../python/README.md) and SciPy. In this arrangement Python
owns the solver and its result object. Each callback evaluates its Mojj
phrase independently.
