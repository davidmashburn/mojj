"""Only -1 denotes a dynamic vector length."""
from fixed import SquareMean


def main() raises:
    print(SquareMean[DType.float64, 1, -2].evaluate([1., 2.]))
