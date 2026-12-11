"""Live lexical highlighting for the interactive Mojj prompt."""
import re
from enum import Enum


class Role(Enum):
    PLAIN = ""
    NOUN = "class:noun"
    VERB = "class:verb"
    MODIFIER = "class:modifier"


SCIENTIFIC_ROOTS = frozenset({"numpy", "scipy"})
QUALIFIED_VERBS = frozenset({"numpy.sum", "scipy.special.entr"})

# Spellings from Syntax.tokenize. In particular, the word 'dot' is a
# derived verb, while the symbol '.' is a conjunction that takes two verbs.
VERB_WORDS = frozenset("""
    abs and append behead cap ceil ceiling circle complement copy cos curtail diagonal
    decrement divide dot double drop eq equal filter floor gather ge greater
    greater_equal gt halve head identity increment iota laminate le left less
    less_equal logarithm log lt match max maximum mean min minimum minus nand
    ne negate nor not or plus pow power ravel reshape residue reverse right
    matmul root rotate shape solve sin sqrt square stitch sum tail take tally times transpose
    unequal numpy_absolute numpy_acosh numpy_add numpy_angle numpy_arccos numpy_arcsin numpy_arctan numpy_arctan2 numpy_asinh numpy_atanh numpy_correlate numpy_convolve numpy_copysign numpy_cos numpy_cosh numpy_deg2rad numpy_divide numpy_fmod numpy_heaviside numpy_hypot numpy_imag numpy_logaddexp numpy_maximum numpy_minimum numpy_exp numpy_exp2 numpy_expm1 numpy_fliplr numpy_flipud numpy_gradient
    numpy_isfinite numpy_isinf numpy_isnan numpy_isneginf numpy_isposinf numpy_i0 numpy_log numpy_logical_not numpy_log1p numpy_log10 numpy_log2 numpy_multiply numpy_nan_to_num numpy_nanmax numpy_nanmean numpy_nanmin numpy_nanprod numpy_nansum numpy_negative numpy_nextafter numpy_positive numpy_power numpy_prod numpy_ptp numpy_rad2deg numpy_real numpy_reciprocal numpy_rint numpy_cbrt numpy_searchsorted numpy_sign numpy_signbit numpy_sin numpy_sinc numpy_sinh numpy_spacing numpy_ceil numpy_conjugate numpy_floor numpy_trunc numpy_sqrt numpy_square numpy_subtract
    numpy_transpose numpy_take numpy_take_along_axis numpy_tan numpy_tanh scipy_special_expit scipy_special_erf scipy_special_erfc scipy_special_exprel
    scipy_special_cbrt scipy_special_entr scipy_special_i0 scipy_special_i0e scipy_special_i1 scipy_special_i1e scipy_special_log1p scipy_special_log_expit scipy_special_log_softmax scipy_special_logit scipy_special_logsumexp scipy_special_ndtr scipy_special_rel_entr
    scipy_special_softmax scipy_special_softplus scipy_special_xlog1py scipy_special_xlogy
""".split())
AXIS_VERBS = frozenset({
    "numpy_all", "numpy_any", "numpy_argmax", "numpy_argmin", "numpy_argsort", "numpy_average",
    "numpy_count_nonzero",
    "numpy_cumprod", "numpy_cumsum", "numpy_diff", "numpy_flip",     "numpy_max", "numpy_mean", "numpy_min",
    "numpy_nanmax",
    "numpy_nanmean",
    "numpy_nanmin",
    "numpy_nanprod",
    "numpy_nansum",
    "numpy_prod", "numpy_ptp", "numpy_sort", "numpy_std", "numpy_sum",
    "numpy_take_along_axis", "numpy_trapezoid", "numpy_var",
    "scipy_integrate_cumulative_trapezoid",
    "scipy_integrate_simpson",
    "scipy_integrate_trapezoid",
    "scipy_special_log_softmax",
    "scipy_special_logsumexp",
    "scipy_special_softmax",
})
AXIS_VERBS = AXIS_VERBS | {"numpy.sum"}
VERB_WORDS = VERB_WORDS | AXIS_VERBS | QUALIFIED_VERBS
MODIFIER_WORDS = frozenset("""
    atop bind derivative flood infix insert of outfix prefix rank reflex repeat scan suffix table
""".split())
GROUP_WORDS = {"group", "end"}

VERB_SYMBOLS = """
    ] [ + - * % *: +: %: # [: = ~: < > <: >: -: -. +. *. <. >. | ^ ^.
    o. $ i. , ,. ,: { {. {: }. }: |. |:
""".split()
MODIFIER_SYMBOLS = ("/", "\\", "\\.", "@", "@:", "&", "~", '"', "^:", ".")
SYMBOLS = {symbol: Role.VERB for symbol in VERB_SYMBOLS}
SYMBOLS.update(dict.fromkeys(MODIFIER_SYMBOLS, Role.MODIFIER))
SYMBOLS["=:"] = Role.PLAIN

# Try longer symbols first. Numeric literals take precedence over the dot
# conjunction, and i. and o. take precedence over identifiers.
_SYMBOL_PATTERN = "|".join(re.escape(s) for s in sorted(SYMBOLS, key=len, reverse=True))
_TOKEN = re.compile(
    r"(?P<number>(?:_?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][_+-]?[0-9]+)?|__?):?)"
    rf"|(?P<symbol>{_SYMBOL_PATTERN})"
    r"|(?P<word>[a-zA-Z][a-zA-Z0-9_]*(?:\.[a-zA-Z][a-zA-Z0-9_]*)*)|\s+|."
)
_DECLARATION = re.compile(r"^\s*modifier\b(?:\s+([A-Za-z][A-Za-z0-9_]*))?(?:\s+([A-Za-z][A-Za-z0-9_]*))?")


def with_modifiers(sentence, modifiers):
    """Supply the native parser only the authored declarations a phrase uses."""
    names = {match[0] for match in _TOKEN.finditer(sentence)
             if match.lastgroup == "word"}
    declarations = [declaration for name, declaration in modifiers.items() if name in names]
    return "\n".join([*declarations, sentence])


def expand_verbs(sentence, verbs):
    """Group each previously parsed verb as one operand in the new phrase."""
    if not verbs:
        return sentence
    if sentence.strip() in verbs:
        return verbs[sentence.strip()]
    fragments = []
    previous = None
    for match in _TOKEN.finditer(sentence):
        token = match[0]
        axis = token == "axis" and previous in AXIS_VERBS
        if match.lastgroup == "word" and token in verbs and not axis:
            fragments.append("(" + verbs[token] + ")")
        else:
            fragments.append(token)
        if not token.isspace():
            previous = token
    return "".join(fragments)


def highlight(line, verbs=(), modifiers=()):
    """Color lexical roles even while a sentence is incomplete."""
    if line.strip() == ":quit":
        return [(Role.PLAIN.value, line)]
    fragments = []
    previous = None
    declaration = _DECLARATION.match(line)
    authored = declaration.group(1) if declaration else None
    formal = declaration.group(2) if declaration else None
    for match in _TOKEN.finditer(line):
        token = match[0]
        role = Role.PLAIN
        if match.lastgroup == "number":
            role = Role.VERB if token.endswith(":") else Role.NOUN
        elif match.lastgroup == "symbol":
            role = SYMBOLS[token]
        elif match.lastgroup == "word":
            if token == formal:
                role = Role.VERB
            elif (token in MODIFIER_WORDS or token in modifiers
                    or (declaration and token in {"modifier", authored})
                    or (token == "axis" and previous in AXIS_VERBS)):
                role = Role.MODIFIER
            elif token in VERB_WORDS or token in verbs:
                role = Role.VERB
            elif token not in GROUP_WORDS and not (declaration and token == "is"):
                role = Role.NOUN
        fragments.append((role.value, token))
        if not token.isspace():
            previous = token
    return fragments


def completion_words(prefix, verbs=(), modifiers=()):
    """Offer core words by default and library words on an explicit prefix."""
    words = VERB_WORDS | MODIFIER_WORDS | GROUP_WORDS | set(verbs) | set(modifiers)
    return sorted(word for word in words if word.startswith(prefix)
                  and (prefix or not word.startswith(("numpy_", "scipy_", "numpy.", "scipy."))))


def highlighted_prompt(verbs, modifiers=()):
    from prompt_toolkit import PromptSession, print_formatted_text
    from prompt_toolkit.formatted_text import FormattedText
    from prompt_toolkit.completion import Completer, Completion
    from prompt_toolkit.lexers import Lexer
    from prompt_toolkit.styles import Style

    class MojjLexer(Lexer):
        def lex_document(self, document):
            lines = document.lines
            return lambda i: highlight(lines[i], verbs, modifiers) if 0 <= i < len(lines) else []

    class MojjCompleter(Completer):
        def get_completions(self, document, complete_event):
            match = re.search(r"[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)*\.?$",
                              document.text_before_cursor)
            prefix = match[0] if match else ""
            for word in completion_words(prefix, verbs, modifiers):
                yield Completion(word, start_position=-len(prefix))

    style = Style.from_dict({
        "noun": "ansigreen",
        "verb": "ansicyan bold",
        "modifier": "ansimagenta underline",
    })
    legend = FormattedText([
        (Role.VERB.value, "verbs"), ("", "   "),
        (Role.NOUN.value, "nouns"), ("", "   "),
        (Role.MODIFIER.value, "modifiers"),
    ])
    print_formatted_text(legend, style=style)
    return PromptSession(lexer=MojjLexer(), completer=MojjCompleter(), style=style).prompt
