from test_scientific_fusion import special_values, word


def main() raises:
    var special = special_values()
    word["numpy.absolute"](special)
    word["numpy.sin"](special)
    word["numpy.cos"](special)
    word["numpy.tanh"](special)
