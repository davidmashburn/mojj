"""Run with the same pinned wheels as tools/scientific_reach.py."""

import sys
from pathlib import Path
import tempfile
import unittest
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from inventory_scientific import discover, np, read_inventory
from scientific_reach import bindings, indexed, phrase_aliases, reconcile, Route


class ReachTests(unittest.TestCase):
    def test_all_roles_without_changing_fit_scope(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "numpy.inv"
            data = b"""numpy.ndarray py:class 1 x -
numpy.ndarray.shape py:attribute 1 x -
numpy.ndarray.sum py:method 1 x -
numpy._private py:function 1 x -
scipy.wrong py:function 1 x -
"""
            path.write_bytes(f"# Sphinx inventory version 2\n# Project: NumPy\n# Version: {np.__version__}\n# zlib\n".encode()
                             + zlib.compress(data))
            self.assertEqual(discover(path, np), ({"numpy.ndarray": "class",
                "numpy.ndarray.shape": "attribute", "numpy.ndarray.sum": "method"}, {}))
            self.assertEqual(read_inventory(path, np), {"numpy.ndarray.sum": ("method", None)})

    def test_shared_objects_do_not_imply_phrase_access(self):
        obj = object()
        exports = {"a": obj, "b": obj, "c": object()}
        rows = list(reconcile({"b": {"fit": "great"}}, {"d": "property"}, exports,
                              {"a": "host_a"}, {"c": "host_c"}))
        self.assertEqual([r["route"] for r in rows],
                         [Route.PHRASE, Route.ABSENT, Route.TYPED, Route.ABSENT])
        self.assertEqual([r["same_object"] for r in rows], ["b", "a", "", ""])
        self.assertEqual([r["fit"] for r in rows], ["", "great", "", ""])
        self.assertEqual([r["mojo"] for r in rows], ["host_a", "", "host_c", ""])

        self.assertEqual(list(phrase_aliases(rows)), [("b", "a")])

    def test_alias_needs_an_unambiguous_phrase(self):
        obj = object()
        rows = list(reconcile({}, {}, dict.fromkeys("abcd", obj), {"a": "x"}, {"b": "y"}))
        self.assertEqual(list(phrase_aliases(rows)), [("c", "a"), ("d", "a")])
        rows = list(reconcile({}, {}, dict.fromkeys("abc", obj), {"a": "x", "b": "y"}, {}))
        with self.assertRaisesRegex(ValueError, "ambiguous phrase aliases for c"):
            list(phrase_aliases(rows))

    def test_lost_census_or_binding_fails(self):
        for fit, phrases, typed in (({"x": {}}, {}, {}), ({}, {"x": "x"}, {}), ({}, {}, {"x": "x"})):
            with self.assertRaisesRegex(ValueError, "undiscovered"):
                list(reconcile(fit, {}, {}, phrases, typed))

    def test_duplicate_rows_fail(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "census.csv"
            path.write_text("api\na\na\n")
            with self.assertRaisesRegex(ValueError, "duplicate"):
                indexed(path, "api")

    def test_registry_and_host_only_utilities(self):
        phrases, typed, adapters = bindings()
        self.assertEqual(phrases["numpy.sum"], "numpy_sum")
        self.assertEqual(typed["numpy.packbits"], "packbits")
        self.assertEqual(typed["numpy.where"], "numpy_where")
        self.assertIn("scipy_sparse_csr_matvec", adapters)
        self.assertFalse(phrases.keys() & typed.keys())


if __name__ == "__main__":
    unittest.main()
