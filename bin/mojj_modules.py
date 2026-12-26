"""File discovery and lexical names for one CLI session."""
import re
from dataclasses import dataclass, field
from enum import Enum
from pathlib import Path

from mojj_frontier import FrontierRules
from mojj_prompt import AXIS_VERBS, GROUP_WORDS, MODIFIER_WORDS, SCIENTIFIC_ROOTS, VERB_WORDS, _TOKEN
from mojj_worklist import NAME, REFERENCE


_NATIVE_WORDS = VERB_WORDS | MODIFIER_WORDS | GROUP_WORDS
_STATEMENTS = tuple(re.compile(pattern, re.DOTALL) for pattern in (
    r"oldest among (?:lowest|highest)",
    rf"unmarked neighbors of ({REFERENCE}) under ({REFERENCE})",
    rf"label ({REFERENCE}) from ({REFERENCE}) and enqueue ({REFERENCE})",
    rf"({REFERENCE}) until frontier empty",
    rf"visit ({NAME}) from ({REFERENCE}) by (.+)",
    r"enqueue (.+)",
    rf"({NAME})(?:\s*=:|[ \t]+is\b)(.*)",
))


def may_be_verb(sentence, modifiers):
    """Skip the extra parser process for literal nouns and noun references."""
    for token in _TOKEN.finditer(sentence):
        if token.lastgroup == "number" and not token[0].endswith(":"):
            return False
        if token.lastgroup == "word" and token[0] not in _NATIVE_WORDS and token[0] not in modifiers:
            return False
    return bool(sentence)


class BindingKind(Enum):
    NOUN = "noun"
    VERB = "verb"
    MODIFIER = "modifier"
    FRONTIER = "frontier"


@dataclass(frozen=True)
class Definition:
    authored: str
    resolved: str


@dataclass(frozen=True)
class Binding:
    kind: BindingKind
    name: str
    definition: Definition | None = None


@dataclass
class Namespace:
    prefix: str = ""
    label: str = ""
    names: dict[str, str] = field(default_factory=dict)
    bindings: dict[str, Binding] = field(default_factory=dict)
    imports: dict[str, "Namespace"] = field(default_factory=dict)
    verbs: dict[str, str] = field(default_factory=dict)
    modifiers: dict[str, str] = field(default_factory=dict)

    def require_binding(self, name):
        if name in self.imports:
            raise ValueError("name already bound as module: " + name)


class Modules:
    def __init__(self, source_root):
        self.source_root = Path(source_root).resolve()
        self.main = Namespace()
        self.loaded = {}
        self.loading = []
        self.verbs = {}
        self.modifiers = {}
        self.evaluations = {}
        self.frontier = FrontierRules()
        self.next_id = 1
        self.used_names = set()
        self.source_names = {}

    def name(self, scope, local):
        if local not in scope.names:
            name = scope.prefix + local
            while name in self.used_names:
                name = f"M{self.next_id}X{local}"
                self.next_id += 1
            self.used_names.add(name)
            scope.names[local] = name
            self.source_names[name] = f"{scope.label}.{local}" if scope.label else local
        return scope.names[local]

    def import_into(self, name, caller, execute, discard):
        if not re.fullmatch(NAME, name):
            raise ValueError("expected 'import NAME'")
        if name in {"i", "o"}:
            raise ValueError(f"module name collides with J spelling: {name}.")
        if name in SCIENTIFIC_ROOTS:
            raise ValueError("module name is reserved for scientific words: " + name)
        if name in caller.bindings:
            raise ValueError("name already bound: " + name)
        if name in caller.imports:
            return
        if name in self.loading:
            raise ValueError("circular import: " + " -> ".join([*self.loading, name]))
        if name not in self.loaded:
            path = self.source_root / (name + ".mojj")
            scope = Namespace(f"M{self.next_id}X", name)
            self.next_id += 1
            self.loading.append(name)
            try:
                try:
                    source = path.open(encoding="utf-8")
                except OSError as exc:
                    raise ValueError(f"cannot import {name}: {path}: {exc.strerror}") from exc
                try:
                    with source:
                        execute(source, scope)
                except BaseException:
                    discard(scope)
                    raise
                self.loaded[name] = scope
            finally:
                self.loading.pop()
        caller.imports[name] = self.loaded[name]

    def qualify(self, sentence, scope, extra=None, skip=(), frontier=False, worklist=False):
        """Resolve exact members before the native parser sees a phrase."""
        bindings = scope.bindings if extra is None else scope.bindings | extra
        stripped = sentence.strip()
        offset = len(sentence) - len(sentence.lstrip())
        patterns = _STATEMENTS[4:] if worklist else _STATEMENTS[:4] if frontier else ()
        structure = next((match for pattern in patterns
                          if (match := pattern.fullmatch(stripped))), None)
        operands = [structure.span(i) for i in range(1, len(structure.groups()) + 1)] if structure else []
        fragments = []
        previous = None
        for match in _TOKEN.finditer(sentence):
            token = match[0]
            keyword = structure and not any(start <= match.start() - offset < end for start, end in operands)
            axis = token == "axis" and previous in AXIS_VERBS
            if match.lastgroup == "word" and token not in skip and not keyword and not axis:
                if "." in token:
                    module, _, member = token.partition(".")
                    if module in SCIENTIFIC_ROOTS:
                        # Native exact lookup owns these names, including its
                        # full-name diagnostics. A local numpy/scipy is unrelated.
                        fragments.append(token)
                        previous = token
                        continue
                    elif module in scope.imports:
                        binding = scope.imports[module].bindings.get(member)
                        if binding is None:
                            raise ValueError("undefined module member: " + token)
                        token = binding.name
                    else:
                        raise ValueError("module not imported: " + module)
                elif token in bindings:
                    token = bindings[token].name
                elif token in scope.imports and token not in _NATIVE_WORDS:
                    raise ValueError("module namespace requires a member: " + token)
                elif scope.prefix and token not in _NATIVE_WORDS:
                    raise ValueError("undefined name: " + token)
                elif token in self.used_names and token not in _NATIVE_WORDS:
                    raise ValueError("undefined name: " + token)
            fragments.append(token)
            if not match[0].isspace():
                previous = match[0]
        return "".join(fragments)

    def bind(self, scope, local, kind, expression="", *, definition=None):
        name = self.name(scope, local)
        scope.bindings[local] = Binding(kind, name, definition)
        scope.verbs.pop(local, None)
        if kind is BindingKind.VERB:
            self.verbs[name] = expression
            scope.verbs[local] = expression
        else:
            self.verbs.pop(name, None)

    def definition(self, reference, scope, native_definition=None):
        """Read saved source, never resolve an authored body against newer bindings."""
        if not re.fullmatch(REFERENCE, reference):
            raise ValueError("expected a verb name after --definition")
        self.qualify(reference, scope)  # Keep normal namespace and member errors.
        if "." in reference:
            module, _, member = reference.partition(".")
            imported = scope.imports.get(module)
            binding = imported.bindings.get(member) if imported else None
        else:
            binding = scope.bindings.get(reference)
        if (binding is None and "." not in reference
                and reference in _NATIVE_WORDS and native_definition is not None):
            phrase = native_definition(reference)
            if phrase:
                return f"{reference} is {phrase}"
        if binding is None or binding.kind is not BindingKind.VERB or binding.definition is None:
            raise ValueError("no authored verb definition: " + reference)
        definition = binding.definition
        resolved = self.humanize(definition.resolved).replace("\n", "\n    ")
        return (f"{reference} is {definition.authored}\n"
                f"  bound as {resolved}")

    def discard(self, scope):
        for name in scope.names.values():
            self.verbs.pop(name, None)
            self.modifiers.pop(name, None)
            self.frontier.rules.pop(name, None)
            self.source_names.pop(name, None)
            self.used_names.discard(name)
        scope.names.clear()
        scope.bindings.clear()
        scope.imports.clear()
        scope.verbs.clear()
        scope.modifiers.clear()

    def humanize(self, message):
        return _TOKEN.sub(lambda match: self.source_names.get(match[0], match[0]), str(message))

    def explanation(self, result):
        """Keep parser ranges aligned while restoring authored noun names."""
        replacements = [(match.start(), match.end(), self.source_names[match[0]])
                        for match in _TOKEN.finditer(result["source"])
                        if match[0] in self.source_names]

        def position(value):
            delta = 0
            for start, end, name in replacements:
                if value < start:
                    break
                if value < end:
                    return start + delta + min(value - start, len(name))
                delta += len(name) - (end - start)
            return value + delta

        return {"source": self.humanize(result["source"]),
                **{key: [[role, position(start), position(end)] for role, start, end in result[key]]
                   for key in ("tokens", "groups")}}
