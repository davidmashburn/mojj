"""A Float32 vector lies outside the Float64 trial."""
from fixed import SquareMean


def main() raises:
    print(SquareMean[DType.float32, 1, 2].evaluate([1., 2.]))
