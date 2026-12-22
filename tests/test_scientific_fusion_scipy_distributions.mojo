from test_scientific_fusion import special_values, word


def main() raises:
    var special = special_values()
    word["scipy.special.expit"](special)
    word["scipy.special.erf"](special)
    word["scipy.special.erfc"](special)
    word["scipy.special.log_expit"](special)
    word["scipy.special.ndtr"](special)
