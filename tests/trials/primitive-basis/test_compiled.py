"""Check trial generation and output framing without a Mojo compiler."""

import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import compiled


class CompiledTrials(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name) / 'quote".mojj'

    def test_rebinding_and_file_isolation(self):
        self.path.write_text("f is times reflex\nf 3\nf is 7\nf\n")
        second = self.path.with_name("other.mojj")
        second.write_text("f is times reflex\nf 4\n")
        source = compiled.program([second, self.path], lambda p: p == "times reflex")
        self.assertEqual(source.count("var env = Session()"), 2)
        self.assertEqual(source.count('assign_phrase["times reflex"]'), 2)
        self.assertIn('evaluate["(times reflex) 3"]', source)
        self.assertIn('assign_phrase["7"](env, "f") != False', source)
        self.assertIn('evaluate["f"]', source)
        self.assertNotIn(self.path.name, source)

    def test_quote_phrases_as_data(self):
        self.path.write_text('x is 2"in\\put\n')
        source = compiled.program([self.path], lambda _: False)
        self.assertIn(r'assign_phrase["2\"in\\put"]', source)

    def test_unsupported_forms(self):
        for line in (":quit", "import other", "modifier m v is v", "visit a from b by c",
                     "a =: 1", "(plus\n) 4", "a is 𝟛"):
            with self.subTest(line=line), self.assertRaises(ValueError):
                self.path.write_text(line)
                compiled.program([self.path], lambda _: False)

    def test_invalid_classifier_response(self):
        with patch("compiled.subprocess.check_output", return_value="unknown"):
            with self.assertRaises(ValueError):
                compiled.classify("parser", "source")

    def test_boundaries_are_ordered_and_complete(self):
        first, second = (compiled.MARKER + str(i) for i in range(2))
        data = f"{first}\n1\n1\n{second}\n2\n"
        self.assertEqual(compiled.results(data, 2), ["1\n1", "2"])
        for bad in ("", first, second, "noise\n" + data, data + second, data + first):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                compiled.results(bad, 2)

    def test_external_paths_rejected(self):
        with self.assertRaises(ValueError):
            compiled.main([str(self.path)])
