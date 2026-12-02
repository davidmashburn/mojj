"""Render parser-provided Mojj spans as a self-contained, script-free page.

Offsets are half-open character offsets into ASCII source. Group order is the
parser's reduction order (children before parents), including equal extents.
This module has no Mojo or third-party Python dependencies.
"""

from dataclasses import dataclass
from enum import Enum
import base64
import hashlib
from html import escape


class TokenRole(Enum):
    VERB = "verb"
    NOUN = "noun"
    ADVERB = "adverb"
    CONJUNCTION = "conjunction"
    GROUP = "group"


class GroupKind(Enum):
    DERIVED_VERB = "derived-verb"
    MONAD = "monad"
    DYAD = "dyad"
    HOOK = "hook"
    FORK = "fork"


_GROUP_LABELS = {
    GroupKind.DERIVED_VERB: "Verb derived by a modifier",
    GroupKind.MONAD: "Monadic application",
    GroupKind.DYAD: "Dyadic application",
    GroupKind.HOOK: "Hook",
    GroupKind.FORK: "Fork",
}


@dataclass(frozen=True)
class _Span:
    kind: TokenRole | GroupKind
    start: int
    end: int
    index: int


_STYLE = """
:root {
  color-scheme: light dark;
  --background: #f6f8fc;
  --panel: #ffffff;
  --text: #1b293d;
  --muted: #526078;
  --edge: #ccd4e0;
  --verb: #1658ac;
  --noun: #00676b;
  --adverb: #806000;
  --conjunction: #344f7a;
  --punctuation: #526078;
  --monad: #7438a5;
  --dyad: #b14f00;
  --hook: #386b18;
  --fork: #ad286d;
}
@media (prefers-color-scheme: dark) {
  :root {
    --background: #131923;
    --panel: #1b2331;
    --text: #e3eaf5;
    --muted: #b4c0d4;
    --edge: #49566b;
    --verb: #8ec3ff;
    --noun: #70dedb;
    --adverb: #ffe183;
    --conjunction: #c0d3f5;
    --punctuation: #b4c0d4;
    --monad: #c6a1ff;
    --dyad: #ffad66;
    --hook: #b3d86b;
    --fork: #ff92c7;
  }
}
body.vscode-dark, body.vscode-high-contrast {
  --background: #131923;
  --panel: #1b2331;
  --text: #e3eaf5;
  --muted: #b4c0d4;
  --edge: #49566b;
  --verb: #8ec3ff;
  --noun: #70dedb;
  --adverb: #ffe183;
  --conjunction: #c0d3f5;
  --punctuation: #b4c0d4;
  --monad: #c6a1ff;
  --dyad: #ffad66;
  --hook: #b3d86b;
  --fork: #ff92c7;
}
body.vscode-light, body.vscode-high-contrast-light {
  --background: #f6f8fc;
  --panel: #ffffff;
  --text: #1b293d;
  --muted: #526078;
  --edge: #ccd4e0;
  --verb: #1658ac;
  --noun: #00676b;
  --adverb: #806000;
  --conjunction: #344f7a;
  --punctuation: #526078;
  --monad: #7438a5;
  --dyad: #b14f00;
  --hook: #386b18;
  --fork: #ad286d;
}
* { box-sizing: border-box; }
body {
  margin: 0;
  padding: clamp(1rem, 4vw, 2.5rem);
  background: var(--background);
  color: var(--text);
  font: 1rem/1.5 system-ui, sans-serif;
}
main { max-width: 72rem; margin: 0 auto; min-width: 0; }
h1 { margin: 0 0 .35rem; font-size: 1.5rem; }
h2 { margin: 0 0 .6rem; font-size: 1rem; }
p { margin: 0 0 1rem; color: var(--muted); }
.expression {
  margin: 0 0 1.5rem;
  padding: 1rem;
  border: 1px solid var(--edge);
  border-radius: .5rem;
  background: var(--panel);
  font: 1.1rem/1.75 ui-monospace, SFMono-Regular, Consolas, monospace;
  white-space: normal;
  tab-size: 4;
}
.expression code { font: inherit; }
.source-line {
  display: block;
  min-height: 1.75em;
  white-space: pre-wrap;
  overflow-wrap: anywhere;
}
.token-verb { color: var(--verb); }
.token-noun { color: var(--noun); }
.token-adverb { color: var(--adverb); }
.token-conjunction { color: var(--conjunction); }
.token-group { color: var(--punctuation); }
.parse-group, .group-swatch {
  border-bottom: 2px solid;
  border-bottom-color: var(--group-color);
}
.parse-group {
  padding-bottom: calc(var(--level) * .3em);
  -webkit-box-decoration-break: clone;
  box-decoration-break: clone;
}
.kind-derived-verb { --group-color: var(--conjunction); border-bottom-width: 1px; }
.kind-monad { --group-color: var(--monad); }
.kind-dyad { --group-color: var(--dyad); border-bottom-style: double; border-bottom-width: 3px; }
.kind-hook { --group-color: var(--hook); border-bottom-style: dashed; }
.kind-fork { --group-color: var(--fork); border-bottom-style: dotted; }
.legend { padding-top: 1rem; border-top: 1px solid var(--edge); }
.legend ul {
  display: flex;
  flex-wrap: wrap;
  gap: .6rem 1.5rem;
  list-style: none;
  padding: 0;
  margin: .5rem 0 1.25rem;
}
.legend li { display: flex; align-items: baseline; gap: .5rem; }
.swatch { font-family: ui-monospace, monospace; font-weight: 700; }
.group-swatch { display: inline-block; width: 2rem; }
.group-details summary { cursor: pointer; }
.group-details li { margin: .8rem 0; }
.group-details code { white-space: pre-wrap; overflow-wrap: anywhere; }
.group-name { color: var(--group-color); font-weight: 700; }
.group-range { color: var(--muted); font-size: .9rem; }
@media (max-width: 28rem) {
  body { padding: .75rem; }
  .expression { padding: .65rem; }
}
"""


def _spans(values, kind_type, length):
    spans = []
    for index, (kind, start, end) in enumerate(values):
        if type(start) is not int or type(end) is not int or not 0 <= start < end <= length:
            raise ValueError("span offsets must satisfy 0 <= start < end <= source length")
        spans.append(_Span(kind_type(kind), start, end, index))
    return spans


def _outer_first(spans):
    # The last reduction is the outer group when extents are equal.
    return sorted(spans, key=lambda span: (span.start, -span.end, -span.index))


def _group_levels(groups):
    """Find underline levels within one source line, innermost at level one."""
    stack, parents, levels = [], {}, {}
    ordered = _outer_first(groups)
    for group in ordered:
        while stack and group.start >= stack[-1].end:
            stack.pop()
        if stack:
            if group.end > stack[-1].end:
                raise ValueError("parse groups must be nested or disjoint")
            parents[group.index] = stack[-1].index
        stack.append(group)
        levels[group.index] = 1
    for group in reversed(ordered):
        if group.index in parents:
            parent = parents[group.index]
            levels[parent] = max(levels[parent], levels[group.index] + 1)
    return levels


def _escape_source(source):
    # Literal CR characters would otherwise be normalized to LF by HTML parsers.
    return escape(source).replace("\r", "&#13;")


def _line_html(source, start, end, tokens, groups):
    local_groups = [
        _Span(group.kind, max(start, group.start), min(end, group.end), group.index)
        for group in groups if max(start, group.start) < min(end, group.end)
    ]
    levels = _group_levels(local_groups)
    maximum = max(levels.values(), default=0)
    opens, closes = {}, {}
    for group in _outer_first(local_groups):
        opens.setdefault(group.start, []).append(group)
        closes.setdefault(group.end, []).insert(0, group)
    local_tokens = [token for token in tokens if token.start < end and token.end > start]
    points = {start, end, *opens, *closes}
    for token in local_tokens:
        points.update((max(start, token.start), min(end, token.end)))
    points = sorted(points)
    parts = [f'<span class="source-line line-level-{maximum}">']
    token_index = 0
    for point_index, position in enumerate(points):
        for group in closes.get(position, []):
            parts.append("</span>")
        for group in opens.get(position, []):
            parts.append(
                f'<span class="parse-group kind-{group.kind.value} level-{levels[group.index]}" '
                f'data-group="{group.index}" title="{_GROUP_LABELS[group.kind]}">'
            )
        if point_index + 1 == len(points):
            continue
        following = points[point_index + 1]
        while token_index < len(local_tokens) and local_tokens[token_index].end <= position:
            token_index += 1
        text = _escape_source(source[position:following])
        if token_index < len(local_tokens) and local_tokens[token_index].start <= position:
            role = local_tokens[token_index].kind
            parts.append(f'<span class="token token-{role.value}" title="{role.value.capitalize()}">{text}</span>')
        else:
            parts.append(text)
    return "".join(parts), maximum


def render_html(
    source: str,
    tokens: list[tuple[str, int, int]],
    groups: list[tuple[str, int, int]],
) -> str:
    """Return a complete offline page, preserving source text and whitespace.

    Token roles are verb, noun, adverb, conjunction, and group. Parse group kinds
    include modifier derivations, applications, and trains. Invalid offsets, overlapping tokens,
    crossing groups, unsupported roles/kinds, and non-ASCII source raise
    ValueError. No user input is interpolated into CSS or executable markup.
    """
    if not source.isascii() or "\0" in source:
        raise ValueError("source must be ASCII text without NUL characters")
    token_spans = sorted(_spans(tokens, TokenRole, len(source)), key=lambda token: token.start)
    if any(left.end > right.start for left, right in zip(token_spans, token_spans[1:])):
        raise ValueError("token spans must not overlap")
    group_spans = _spans(groups, GroupKind, len(source))
    _group_levels(group_spans)  # Validate before splitting groups across lines.

    rendered, maximum, start = [], 0, 0
    lines = source.split("\n")
    for index, line in enumerate(lines):
        end = start + len(line)
        fragment, level = _line_html(source, start, end, token_spans, group_spans)
        newline = "\n" if index + 1 < len(lines) else ""
        rendered.append(fragment + newline + "</span>")
        maximum = max(maximum, level)
        start = end + len(newline)

    levels_css = "\n".join(
        f".level-{level} {{ --level: {level}; }}\n"
        f".line-level-{level} {{ line-height: calc(1.75em + {level} * .6em); }}"
        for level in range(maximum + 1)
    )
    style = _STYLE + levels_css
    digest = base64.b64encode(hashlib.sha256(style.encode()).digest()).decode("ascii")
    token_legend = "".join(
        f'<li><span class="swatch token-{role.value}" aria-hidden="true">Aa</span>'
        f'{"Grouping punctuation" if role is TokenRole.GROUP else role.value.capitalize()}</li>'
        for role in TokenRole
    )
    patterns = {
        GroupKind.DERIVED_VERB: "thin solid",
        GroupKind.MONAD: "solid", GroupKind.DYAD: "double",
        GroupKind.HOOK: "dashed", GroupKind.FORK: "dotted",
    }
    group_legend = "".join(
        f'<li><span class="group-swatch kind-{kind.value}" aria-hidden="true"></span>'
        f'{_GROUP_LABELS[kind]} ({patterns[kind]})</li>'
        for kind in GroupKind
    )
    group_details = "".join(
        f'<li><span class="group-name kind-{group.kind.value}">{_GROUP_LABELS[group.kind]}</span> '
        f'<span class="group-range">characters {group.start + 1}–{group.end}</span><br>'
        f'<code>{_escape_source(source[group.start:group.end])}</code></li>'
        for group in group_spans
    )
    if group_details:
        group_label = "group" if len(group_spans) == 1 else "groups"
        group_details = (
            f'<details class="group-details"><summary>Inspect {len(group_spans)} parser {group_label}</summary>'
            f'<ol aria-label="Parser reductions, innermost first">{group_details}</ol></details>'
        )
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'sha256-{digest}'; base-uri 'none'; form-action 'none'">
<title>Mojj expression</title>
<style>{style}</style>
</head>
<body>
<main>
<h1>Mojj expression</h1>
<p id="expression-help">Colors show the role of each token. Nested underlines show how the phrase is built.</p>
<pre class="expression" aria-label="Mojj source" aria-describedby="expression-help"><code id="mojj-source">{''.join(rendered)}</code></pre>
<section class="legend" aria-labelledby="legend-title">
<h2 id="legend-title">Legend</h2>
<ul aria-label="Token roles">{token_legend}</ul>
<ul aria-label="Parser groups">{group_legend}</ul>
{group_details}
</section>
</main>
</body>
</html>
"""
