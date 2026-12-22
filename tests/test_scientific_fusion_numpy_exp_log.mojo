from test_scientific_fusion import special_values, word


def main() raises:
    var special = special_values()
    word["numpy.exp"](special)
    word["numpy.log"](special)
    word["numpy.expm1"](special)
    word["numpy.log1p"](special)
    word["numpy.sqrt"](special)
