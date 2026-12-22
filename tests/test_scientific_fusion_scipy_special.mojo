from test_scientific_fusion import special_values, word


def main() raises:
    var special = special_values()
    word["scipy.special.entr"](special)
    word["scipy.special.exprel"](special)
    word["scipy.special.softplus"](special)
    word["scipy.special.logit"](special)
    word["scipy.special.cbrt"](special)
    word["scipy.special.log1p"](special)
