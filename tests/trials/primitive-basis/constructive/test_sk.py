"""Scope and argument order at the boundary between binding and linking."""

from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase, main

from sk import compile_words, observe


class BindingTest(TestCase):
    def compile(self, source):
        with TemporaryDirectory() as directory:
            path = Path(directory) / "test.sk"
            path.write_text(source)
            return compile_words(path)

    def test_parameters_cannot_capture_generated_combinators(self):
        for name in ("S", "K"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                self.compile(f"pick {name} y = {name}\n")

    def test_parameters_can_shadow_ordinary_definitions(self):
        words = self.compile("x = K\npick x y = x\n")
        self.assertEqual(observe(words["pick"], "first", "second"), ("first", []))

    def test_step_limit_applies_to_one_observation(self):
        words = self.compile("pick x y = x")
        with self.assertRaisesRegex(RuntimeError, "step budget"):
            observe(words["pick"], "first", "second", limit=1)
        self.assertEqual(observe(words["pick"], "first", "second"), ("first", []))

    def test_duplicate_definitions_and_parameters(self):
        for source in ("S = K", "K = S", "f = K\nf = S", "f x x = x"):
            with self.subTest(source=source), self.assertRaises(ValueError):
                self.compile(source)

    def test_only_earlier_definitions_are_in_scope(self):
        for source in ("f x = f x", "f = g\ng = K"):
            with self.subTest(source=source), self.assertRaises(KeyError):
                self.compile(source)


if __name__ == "__main__":
    main()
