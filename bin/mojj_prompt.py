"""Live lexical highlighting for the interactive Mojj prompt."""
import re
from enum import Enum


class Role(Enum):
    PLAIN = ""
    NOUN = "class:noun"
    VERB = "class:verb"
    MODIFIER = "class:modifier"


SCIENTIFIC_ROOTS = frozenset({"numpy", "scipy"})
QUALIFIED_VERBS = frozenset("""
    numpy.absolute
    numpy.acosh
    numpy.add
    numpy.all
    numpy.angle
    numpy.any
    numpy.arccos
    numpy.arcsin
    numpy.arctan
    numpy.arctan2
    numpy.argmax
    numpy.argmin
    numpy.argsort
    numpy.asinh
    numpy.atanh
    numpy.average
    numpy.cbrt
    numpy.ceil
    numpy.conjugate
    numpy.convolve
    numpy.copysign
    numpy.correlate
    numpy.cos
    numpy.cosh
    numpy.count_nonzero
    numpy.cumprod
    numpy.cumsum
    numpy.deg2rad
    numpy.diff
    numpy.divide
    numpy.exp
    numpy.exp2
    numpy.expm1
    numpy.flip
    numpy.fliplr
    numpy.flipud
    numpy.floor
    numpy.fmod
    numpy.gradient
    numpy.heaviside
    numpy.hypot
    numpy.i0
    numpy.imag
    numpy.isfinite
    numpy.isinf
    numpy.isnan
    numpy.isneginf
    numpy.isposinf
    numpy.log
    numpy.log10
    numpy.log1p
    numpy.log2
    numpy.logaddexp
    numpy.logical_not
    numpy.max
    numpy.maximum
    numpy.mean
    numpy.min
    numpy.minimum
    numpy.multiply
    numpy.nan_to_num
    numpy.nanmax
    numpy.nanmean
    numpy.nanmin
    numpy.nanprod
    numpy.nansum
    numpy.negative
    numpy.nextafter
    numpy.positive
    numpy.power
    numpy.prod
    numpy.ptp
    numpy.rad2deg
    numpy.real
    numpy.reciprocal
    numpy.rint
    numpy.searchsorted
    numpy.sign
    numpy.signbit
    numpy.sin
    numpy.sinc
    numpy.sinh
    numpy.sort
    numpy.spacing
    numpy.sqrt
    numpy.square
    numpy.std
    numpy.subtract
    numpy.sum
    numpy.take
    numpy.take_along_axis
    numpy.tan
    numpy.tanh
    numpy.transpose
    numpy.trapezoid
    numpy.trunc
    numpy.var
    scipy.integrate.cumulative_trapezoid
    scipy.integrate.simpson
    scipy.integrate.trapezoid
    scipy.special.cbrt
    scipy.special.entr
    scipy.special.erf
    scipy.special.erfc
    scipy.special.expit
    scipy.special.exprel
    scipy.special.i0
    scipy.special.i0e
    scipy.special.i1
    scipy.special.i1e
    scipy.special.log1p
    scipy.special.log_expit
    scipy.special.log_softmax
    scipy.special.logit
    scipy.special.logsumexp
    scipy.special.ndtr
    scipy.special.rel_entr
    scipy.special.softmax
    scipy.special.softplus
    scipy.special.xlog1py
    scipy.special.xlogy
""".split())

# Spellings from Syntax.tokenize. In particular, the word 'dot' is a
# derived verb, while the symbol '.' is a conjunction that takes two verbs.
VERB_WORDS = frozenset("""
    abs and append behead cap ceil ceiling circle complement copy cos curtail diagonal
    decrement divide dot double drop eq equal filter floor gather ge greater
    greater_equal gt halve head identity increment iota laminate le left less
    less_equal logarithm log lt match max maximum mean min minimum minus nand
    ne negate nor not or plus pow power ravel reshape residue reverse right
    matmul root rotate shape sign solve sin sqrt square stitch sum tail take tally times transpose
    unequal
""".split()) | QUALIFIED_VERBS
AXIS_VERBS = frozenset({
    "numpy.all", "numpy.any", "numpy.argmax", "numpy.argmin", "numpy.argsort", "numpy.average",
    "numpy.count_nonzero",
    "numpy.cumprod", "numpy.cumsum", "numpy.diff", "numpy.flip",     "numpy.max", "numpy.mean", "numpy.min",
    "numpy.nanmax",
    "numpy.nanmean",
    "numpy.nanmin",
    "numpy.nanprod",
    "numpy.nansum",
    "numpy.prod", "numpy.ptp", "numpy.sort", "numpy.std", "numpy.sum",
    "numpy.take_along_axis", "numpy.trapezoid", "numpy.var",
    "scipy.integrate.cumulative_trapezoid",
    "scipy.integrate.simpson",
    "scipy.integrate.trapezoid",
    "scipy.special.log_softmax",
    "scipy.special.logsumexp",
    "scipy.special.softmax",
})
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
                  and (prefix or word not in QUALIFIED_VERBS))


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
