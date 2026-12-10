# A two-file trial for phrase modules

Implemented for the Mojj CLI on December 10, 2026. [CLI semantics](https://github.com/davidmashburn/mojj/blob/4d1137b6510ee2aace3e5848d75bd80883a04195/docs/CLI.md) · [Runnable two-file XOR example](https://github.com/davidmashburn/mojj/blob/4d1137b6510ee2aace3e5848d75bd80883a04195/examples/algorithms/xor/README.md). Dots are the chosen spelling for qualified names. The separate [scientific word pilot](qualified-library-words.md) proposes dotted spellings for built-in operations. This trial asks how an author supplies a word from another file. The aim is a rule small enough to predict a program's behavior by reading it.

Library file, `stats.mojj`:

```text
energy is sum of square
```

Caller:

```text
import stats
stats.energy samples
```

Resolve a module against one explicit source root. Evaluate its file in its own namespace once per session. Expose the top-level names it defines by default. Imports stay local to the importing file. A qualified reference selects that exact name, and a verb resolves its helpers in its defining module. This borrows file discovery from Python and Mojo and default visibility from Haskell. The trial needs no export keyword, locale search path, package manifest, or re-export mechanism. [Haskell module visibility](https://www.haskell.org/onlinereport/haskell2010/haskellch5.html)

Noun assignments compute their values when the file runs. Verb definitions retain structure and await arguments. Import suppresses interactive display. Explicit effects run in source order. On failure, stop at the offending line and leave the module name unbound in the caller. Earlier effects can persist. Report a circular import with its path. The top-level file runner continues after a failed sentence. An imported file stops on the first error. [Import and recovery tests](https://github.com/davidmashburn/mojj/blob/4d1137b6510ee2aace3e5848d75bd80883a04195/tests/test_modules.py)

The XOR example calls `layers.dense` twice and differentiates `layers.activation` in the caller. The module tests also differentiate an imported `square of increment` and verify that its slope at 2 is 6. Inside `layers.mojj`, `dense` uses the local definitions of `affine` and `activation`. The CLI loads the sibling file when the script starts. Native Mojo `Expr` and Python `prepare` accept phrase strings independently of the CLI file loader. [Layer definitions](https://github.com/davidmashburn/mojj/blob/4d1137b6510ee2aace3e5848d75bd80883a04195/examples/algorithms/xor/layers.mojj) · [Caller](https://github.com/davidmashburn/mojj/blob/4d1137b6510ee2aace3e5848d75bd80883a04195/examples/algorithms/xor/xor.mojj).

Reconsider lazy nouns if a real library needs an expensive shared value whose computation most callers can skip.
