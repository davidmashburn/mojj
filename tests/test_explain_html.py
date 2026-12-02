"""Focused checks for the offline explain page; no Mojo or browser needed."""

import base64
import hashlib
from html.parser import HTMLParser
from pathlib import Path
import re
import sys
import unittest


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "bin"))
from mojj_explain_html import GroupKind, TokenRole, render_html


class ExplainedPage(HTMLParser):
    def __init__(self, html):
        super().__init__()
        self.source = []
        self.tokens = []
        self.groups = []
        self.lines = []
        self.tags = []
        self.csp = ""
        self.styles = []
        self.stack = []
        self.in_code = False
        self.in_style = False
        self.feed(html)

    def handle_starttag(self, tag, attributes):
        attrs = dict(attributes)
        self.tags.append((tag, attrs))
        if tag == "code" and attrs.get("id") == "mojj-source":
            self.in_code = True
        if tag == "style":
            self.in_style = True
        if tag == "meta" and attrs.get("http-equiv") == "Content-Security-Policy":
            self.csp = attrs["content"]
        if self.in_code and tag == "span":
            classes = attrs.get("class", "").split()
            entry = (attrs, [])
            self.stack.append(entry)
            if "parse-group" in classes:
                self.groups.append(entry)
            if "token" in classes:
                self.tokens.append(entry)
            if "source-line" in classes:
                self.lines.append(entry)

    def handle_endtag(self, tag):
        if self.in_code and tag == "span":
            self.stack.pop()
        if tag == "code":
            if self.stack:
                raise AssertionError("unclosed source spans")
            self.in_code = False
        if tag == "style":
            self.in_style = False

    def handle_data(self, data):
        if self.in_code:
            self.source.append(data)
            for _, parts in self.stack:
                parts.append(data)
        if self.in_style:
            self.styles.append(data)

    @property
    def text(self):
        return "".join(self.source)


class RenderHtmlTest(unittest.TestCase):
    def page(self, source, tokens=(), groups=()):
        html = render_html(source, list(tokens), list(groups))
        page = ExplainedPage(html)
        self.assertEqual(page.text, source)
        return html, page

    def test_every_token_role_and_uncolored_gaps(self):
        source = "(+ insert rank 1) A"
        tokens = [("group", 0, 1), ("verb", 1, 2), ("adverb", 3, 9),
                  ("conjunction", 10, 14), ("noun", 15, 16), ("group", 16, 17),
                  ("noun", 18, 19)]
        _, page = self.page(source, tokens)
        self.assertEqual(
            [(attrs["class"].split()[1], "".join(parts)) for attrs, parts in page.tokens],
            [(f"token-{role}", source[start:end]) for role, start, end in tokens],
        )
        self.assertEqual({TokenRole(role) for role, _, _ in tokens}, set(TokenRole))

    def test_nested_equal_and_disjoint_groups_follow_reduction_order(self):
        source = "abcdefgh ij"
        groups = [("monad", 2, 4), ("dyad", 1, 5), ("hook", 0, 8),
                  ("fork", 0, 8), ("derived-verb", 9, 11)]
        _, page = self.page(source, groups=groups)
        self.assertEqual(
            [(attrs["data-group"], "".join(parts)) for attrs, parts in page.groups],
            [("3", "abcdefgh"), ("2", "abcdefgh"), ("1", "bcde"),
             ("0", "cd"), ("4", "ij")],
        )
        self.assertEqual(
            [re.search(r"level-(\d+)", attrs["class"]).group(1) for attrs, _ in page.groups],
            ["4", "3", "2", "1", "1"],
        )
        self.assertEqual({GroupKind(kind) for kind, _, _ in groups}, set(GroupKind))

    def test_groups_and_tokens_split_at_multiline_boundaries(self):
        source = "abc\n\ndef ghi\n"
        _, page = self.page(source, [("noun", 0, 3), ("noun", 5, 12)],
                            [("monad", 6, 8), ("dyad", 5, 12), ("fork", 0, 12)])
        self.assertEqual(["".join(parts) for _, parts in page.lines],
                         ["abc\n", "\n", "def ghi\n", ""])
        self.assertEqual([attrs["class"].split()[1] for attrs, _ in page.lines],
                         ["line-level-1", "line-level-0", "line-level-3", "line-level-0"])
        self.assertEqual(["".join(parts) for attrs, parts in page.groups
                          if attrs["data-group"] == "2"], ["abc", "def ghi"])

    def test_token_colors_survive_group_boundaries_and_unsorted_input(self):
        _, page = self.page("alpha beta", [("noun", 6, 10), ("verb", 0, 5)],
                            [("monad", 2, 8), ("dyad", 0, 10)])
        self.assertEqual(
            [(attrs["class"].split()[1], "".join(parts)) for attrs, parts in page.tokens],
            [("token-verb", "al"), ("token-verb", "pha"),
             ("token-noun", "be"), ("token-noun", "ta")],
        )
        self.assertEqual(["".join(parts) for _, parts in page.groups], ["alpha beta", "pha be"])

    def test_empty_and_whitespace_source_round_trip(self):
        for source in ("", "\n", "\n\n", "  \t\n    ", "a\r\nb\rc\n"):
            with self.subTest(source=source):
                self.page(source)

    def test_all_source_is_escaped_and_page_is_offline_with_hashed_css(self):
        source = '<script>alert("x")</script> & </style> \' onload="bad"'
        html, page = self.page(source, [("noun", 0, len(source))], [("monad", 0, len(source))])
        self.assertNotIn("<script>", html)
        self.assertNotIn("</style> '", html)
        self.assertFalse({tag for tag, _ in page.tags} & {"script", "iframe", "img", "link", "object"})
        self.assertFalse(any(name.startswith("on") or name in {"href", "src", "style"}
                             for _, attrs in page.tags for name in attrs))
        digest = base64.b64encode(hashlib.sha256("".join(page.styles).encode()).digest()).decode()
        self.assertIn(f"style-src 'sha256-{digest}'", page.csp)
        self.assertIn("default-src 'none'", page.csp)
        self.assertIn("base-uri 'none'", page.csp)

    def test_legend_has_accessible_names_and_theme_and_wrapping_rules(self):
        html, page = self.page("x")
        attrs = [attrs for tag, attrs in page.tags if tag == "ul"]
        self.assertEqual([item["aria-label"] for item in attrs], ["Token roles", "Parser groups"])
        self.assertIn('aria-labelledby="legend-title"', html)
        css = "".join(page.styles)
        for rule in ("prefers-color-scheme: dark", "body.vscode-light", "body.vscode-dark",
                     "white-space: pre-wrap", "overflow-wrap: anywhere", "box-decoration-break: clone"):
            self.assertIn(rule, css)

    def test_keyboard_accessible_details_describe_each_group_without_color(self):
        html, page = self.page("sum x", [("verb", 0, 3), ("noun", 4, 5)], [("monad", 0, 5)])
        self.assertIn("<summary>Inspect 1 parser group</summary>", html)
        self.assertIn('aria-label="Parser reductions, innermost first"', html)
        self.assertIn("characters 1–5", html)
        self.assertIn("<code>sum x</code>", html)
        self.assertIn("Monadic application (solid)", html)

    def test_invalid_metadata_is_rejected(self):
        cases = [
            ([("unknown", 0, 1)], []), ([("noun\" onclick=\"x", 0, 1)], []),
            ([("noun", -1, 2)], []), ([("noun", 0, 4)], []),
            ([("noun", 1, 1)], []), ([("noun", 0, 2), ("verb", 1, 3)], []),
            ([("noun", False, 1)], []), ([], [("unknown", 0, 1)]),
            ([], [("monad", 0, 2), ("dyad", 1, 3)]),
        ]
        for tokens, groups in cases:
            with self.subTest(tokens=tokens, groups=groups), self.assertRaises(ValueError):
                render_html("abc", tokens, groups)
        for source in ("caf\N{LATIN SMALL LETTER E WITH ACUTE}", "a\0b"):
            with self.subTest(source=source), self.assertRaises(ValueError):
                render_html(source, [], [])


if __name__ == "__main__":
    unittest.main()
