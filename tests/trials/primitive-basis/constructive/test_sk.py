"""Scope and argument order at the boundary between binding and linking."""

from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase, main

import lambda_terms as terms
from sk import K, S, apply, compile_words, observe


class NestedFunctionsTest(TestCase):
    def test_church_answers(self):
        terms.check(terms.closed(terms.ZERO_TEST), terms.closed(terms.TO_SCOTT),
                    terms.closed(terms.SUCCESSOR),
                    (terms.closed(terms.numeral(n)) for n in range(65)))

    def test_binary_church_answers(self):
        terms.check_binary(terms.closed(terms.ADDITION), terms.closed(terms.MULTIPLICATION),
                           (terms.closed(terms.numeral(n)) for n in range(9)))

    def test_binary_results_have_exact_scott_bounds(self):
        left, right = (terms.closed(terms.numeral(n)) for n in (2, 3))
        for operation, expected in ((terms.ADDITION, 5), (terms.MULTIPLICATION, 6)):
            with self.subTest(operation=operation):
                result = apply(terms.closed(operation), left, right)
                with self.assertRaisesRegex(RuntimeError, "size budget"):
                    terms.read_scott(result, limit=expected - 1)
                self.assertEqual(terms.read_scott(result, limit=expected), expected)

    def test_binary_programs_in_a_reusable_closure(self):
        # Capture the operation and left operand, then compose the Scott
        # result with NEXT. Every right operand uses the same closure.
        incremented = terms.Lam("op", terms.Lam("m", terms.Lam("n",
            (terms.NEXT, (("op", "m"), "n")))))
        wrapper = terms.closed(incremented)
        left = terms.closed(terms.numeral(3))
        for operation in (terms.ADDITION, terms.MULTIPLICATION):
            closure = apply(wrapper, terms.closed(operation), left)
            for n in (0, 4, 1, 3, 0):
                expected = (3 + n if operation is terms.ADDITION else 3 * n) + 1
                result = apply(closure, terms.closed(terms.numeral(n)))
                for _ in range(2):
                    self.assertEqual(terms.read_scott(result, limit=expected), expected)

    def test_shadowing_and_reserved_names(self):
        for name in (S, K, "x"):
            choose = terms.closed(terms.Lam(name, terms.Lam(name, name)))
            self.assertEqual(observe(choose, "first", "last"), ("last", []))
            with self.assertRaisesRegex(ValueError, "free variable"):
                terms.closed(terms.Lam("y", name))

    def test_scott_limits_and_bad_constructor(self):
        with self.assertRaises(ValueError):
            terms.numeral(-1)
        with self.assertRaisesRegex(RuntimeError, "size budget"):
            terms.read_scott(apply(terms.closed(terms.NEXT), terms.closed(terms.ZERO)), limit=0)
        with self.assertRaisesRegex(ValueError, "malformed Scott numeral"):
            terms.read_scott(terms.closed(terms.NO), limit=1)


class StructuralTest(TestCase):
    def test_ravel_after_itemize_preserves_raw_atoms(self):
        from check import WORDS, decode_noun, encode_noun, structural_sources

        for source in structural_sources():
            tag, dims, atoms = source
            with self.subTest(tag=tag, dims=dims):
                term = encode_noun(source)
                actual = decode_noun(apply(WORDS["ravel"], apply(WORDS["itemize"], term)))
                self.assertEqual(actual, (tag, [len(atoms)], atoms))


class SharingTest(TestCase):
    def test_none_is_a_valid_probe(self):
        choice = apply(K, None, S)
        for _ in range(2):
            self.assertEqual(observe(choice, None), (None, [None]))

    def test_recursive_map_with_shared_function(self):
        from check import WORDS, decode_bit, encode_bit, encode_list, items

        negate = apply(WORDS["map"], WORDS["not"])
        for bits in ([], [True, False], [False], []):
            result = apply(negate, encode_list(map(encode_bit, bits)))
            for _ in range(2):
                self.assertEqual(list(map(decode_bit, items(result))),
                                 [not bit for bit in bits])

    def test_discarded_argument_can_be_collected(self):
        import gc
        import weakref

        class Payload:
            pass

        data = Payload()
        reference = weakref.ref(data)
        choice = apply(K, K, data)
        del data
        self.assertEqual(observe(choice, "yes", "no"), ("yes", []))
        gc.collect()
        self.assertIsNone(reference())
        self.assertEqual(observe(choice, "other", "no"), ("other", []))

    def test_forwarding_chain_keeps_the_callers_arguments_separate(self):
        # First demand follows every cached link, and the second needs
        # just the shortcut. The result must still accept fresh probes.
        choice = K
        for _ in range(100):
            link = apply(K, choice, S)
            link.replace(choice)
            choice = link
        with self.assertRaisesRegex(RuntimeError, "step budget"):
            observe(choice, "a", "b", limit=20)
        self.assertEqual(observe(choice, "a", "b"), ("a", []))
        self.assertEqual(observe(choice, "c", "d", limit=20), ("c", []))

    def test_other_uses_of_a_partial_application_survive(self):
        # S K K x = x. Saturating it twice must leave the shared S K K intact.
        identity = apply(S, K, K)
        first = apply(identity, K)
        second = apply(identity, apply(K, identity))
        for _ in range(2):
            self.assertEqual(observe(first, "x", "y"), ("x", []))
            self.assertEqual(observe(second, "x", "y"), ("y", []))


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
