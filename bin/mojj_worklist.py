"""Lower a CLI worklist block to a single Mojo cell of compiled Mojj phrases."""
import json
import re

from mojj_prompt import expand_verbs, with_modifiers

NAME = r"[A-Za-z][A-Za-z0-9_]*"
REFERENCE = rf"{NAME}(?:\.{NAME})*"
ASSIGN = re.compile(rf"^({NAME})(?:\s*=:|[ \t]+is\b)(.*)$", re.DOTALL)
VISIT = re.compile(rf"visit\s+({NAME})\s+from\s+({REFERENCE})\s+by\s+(.+)")


def lower_visit(header: str, body: list[str], verbs: dict[str, str],
                modifiers: dict[str, str] | None = None) -> str:
    modifiers = modifiers or {}
    match = VISIT.fullmatch(header)
    if not match:
        raise ValueError("expected 'visit site from frontier by priorities'")
    site, initial, priority = match.groups()

    def value(phrase):
        phrase = expand_verbs(phrase, verbs).strip()
        if not phrase or not phrase.isascii() or not phrase.replace("\t", " ").isprintable():
            raise ValueError("expected an ASCII Mojj phrase in visit")
        return f"evaluate[{json.dumps(with_modifiers(phrase, modifiers))}](env)"

    names = {site}
    steps = []
    for line in body:
        if not line.strip():
            continue
        if not line.startswith("    ") or line[4:5].isspace():
            raise ValueError("indent each visit statement by four spaces")
        statement = line.strip()
        binding = ASSIGN.fullmatch(statement)
        if binding:
            name, phrase = binding.groups()
            if name == site:
                raise ValueError("cannot reassign the current site within visit")
            names.add(name)
            steps.append(f'env.assign("{name}", {value(phrase)})')
        else:
            words = statement.split(maxsplit=1)
            if len(words) != 2 or words[0] != "enqueue":
                raise ValueError("expected a noun assignment or enqueue in visit")
            steps.append(f"worklist.enqueue({value(words[1])})")
    if not steps:
        raise ValueError("visit requires an indented body")
    if names.intersection(verbs):
        raise ValueError("visit bindings must be noun names")
    if names.intersection(modifiers):
        raise ValueError("visit bindings cannot replace modifiers")
    return "\n".join([
        *(f'validate_name("{name}")' for name in sorted(names)),
        f"var worklist = SiteWorklist({value(priority)})",
        f"worklist.enqueue({value(initial)})",
        "while worklist.has_items():",
        f'    env.assign("{site}", Noun(worklist.pop()))',
        *("    " + step for step in steps),
    ])
