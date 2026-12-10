# A two-file trial for phrase modules

Design candidate, December 10, 2026. Dots are the chosen spelling for qualified names. The [scientific word pilot](qualified-library-words.md) resolves built-in operations. This trial asks how an author supplies a word from another file. The aim is a rule small enough to predict a program's behavior by reading it.

Proposed library file, `stats.mojj`:

```text
energy is sum of square
```

Proposed caller:

```text
import stats
stats.energy samples
```

Resolve a module against one explicit source root. Evaluate its file in its own namespace once per session. Expose the top-level names it defines by default. Imports stay local to the importing file. A qualified reference selects that exact name, and a verb resolves its helpers in its defining module. This borrows file discovery from Python and Mojo and default visibility from Haskell. The trial needs no export keyword, locale search path, package manifest, or re-export mechanism. [Haskell module visibility](https://www.haskell.org/onlinereport/haskell2010/haskellch5.html)

Noun assignments compute their values when the file runs. Verb definitions retain structure and await arguments. Import suppresses interactive display. Explicit effects run in source order. On failure, stop at the offending line and leave the module name unbound in the caller. Earlier effects can persist. Report a circular import with its path. These are proposed import rules; today's file runner has its own error behavior. [Current CLI](https://github.com/davidmashburn/mojj/blob/81c103d/docs/CLI.md)

Move a verb and a helper from one file into two. Check its value, its description, helper lookup when the caller defines the same name, and exact failure for a misspelled member. Import twice and check initialization occurs once. Exercise a failed initializer and a cycle. When differentiation exists, derive the same verb across the file boundary. Reconsider lazy nouns if a real library needs an expensive shared value whose computation most callers can skip.
