"""This composition cannot reduce a matrix to the promised scalar."""
from fixed import SquareMean


def main() raises:
    print(SquareMean[DType.float64, 2, 4].evaluate([1., 2., 3., 4.]))
