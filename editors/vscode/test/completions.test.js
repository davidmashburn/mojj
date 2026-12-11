const assert = require("node:assert/strict");
const test = require("node:test");
const { registerCompletions } = require("../completions");

function fixture(...lines) {
  let complete, invalidate;
  const document = { lineAt: line => ({ text: lines[line] }) };
  const kinds = { Function: 2, Variable: 5, Keyword: 13, Operator: 23 };
  registerCompletions({
    CompletionItemKind: kinds,
    CompletionItem: class { constructor(label, kind) { Object.assign(this, { label, kind }); } },
    Range: class { constructor(line, start, endLine, end) { Object.assign(this, { line, start, endLine, end }); } },
    languages: { registerCompletionItemProvider(id, provider, trigger) {
      assert.equal(id, "mojj");
      assert.equal(trigger, " ");
      complete = provider.provideCompletionItems;
    } },
    workspace: { onDidChangeTextDocument(listener) { invalidate = listener; } },
  }, { subscriptions: [] });
  return {
    items(line, character = lines[line].length, triggerCharacter) {
      return complete(document, { line, character }, {}, { triggerCharacter });
    },
    change(line, text) {
      lines[line] = text;
      invalidate({ document, contentChanges: [{ range: { start: { line } } }] });
    },
    kinds,
  };
}

test("replaces the whole identifier including an existing suffix", () => {
  const h = fixture("A numpy_suZZ B");
  const items = h.items(0, 10);
  assert.deepEqual(items.map(i => i.label), ["numpy_subtract", "numpy_sum"]);
  assert.equal(items[0].kind, h.kinds.Function);
  assert.deepEqual([items[0].range.start, items[0].range.end], [2, 12]);
});

test("completes exact qualified words and replaces every path segment", () => {
  const phrase = "A scipy.special.enZZ B";
  const h = fixture("numpy.s", "scipy.special.", phrase, "numpy.sum ", "scipy.special.entr ", "fake.numpy.sum ax", "");
  assert.deepEqual(h.items(0).map(i => i.label), ["numpy.sum"]);
  assert.deepEqual(h.items(1).map(i => i.label), ["scipy.special.entr"]);
  const [item] = h.items(2, phrase.indexOf("ZZ"));
  assert.equal(item.label, "scipy.special.entr");
  assert.equal(phrase.slice(0, item.range.start) + item.label + phrase.slice(item.range.end),
    "A scipy.special.entr B");
  assert.deepEqual(h.items(3, 10, " ").map(i => i.label), ["axis"]);
  assert.deepEqual(h.items(4, 19, " "), []);
  assert.deepEqual(h.items(5), []);
  assert.ok(h.items(6).every(i => !/^(numpy|scipy)[_.]/.test(i.label)));
});

test("keeps operands next to completed dotted J verbs", () => {
  for (const [phrase, glyph] of [["+/i.3", "i."], ["o.1", "o."]]) {
    const end = phrase.indexOf(glyph) + glyph.length;
    const item = fixture(phrase).items(0, end).find(entry => entry.label === glyph);
    assert.ok(item);
    assert.equal(phrase.slice(0, item.range.start) + item.label + phrase.slice(item.range.end), phrase);
  }
});

test("keeps an adjacent decimal outside a qualified completion", () => {
  const phrase = "numpy.sum.5";
  const h = fixture(phrase);
  const [item] = h.items(0, "numpy.su".length);
  assert.equal(item.label, "numpy.sum");
  assert.equal(phrase.slice(0, item.range.start) + item.label + phrase.slice(item.range.end), phrase);
});

test("offers axis after an adjacent arithmetic symbol", () => {
  const h = fixture("1+numpy_sum ax", "1+numpy.sum ax");
  assert.deepEqual(h.items(0).map(i => i.label), ["axis"]);
  assert.deepEqual(h.items(1).map(i => i.label), ["axis"]);
});

test("offers axis after supported verbs across whitespace and only there", () => {
  const h = fixture("numpy_diff", "  ax", "numpy_sum ", "numpy_add ", "mynumpy_sum ax");
  const axis = h.items(1)[0];
  assert.equal(axis.label, "axis");
  assert.equal(axis.kind, h.kinds.Operator);
  assert.match(axis.detail, /conjunction/);
  assert.deepEqual(h.items(2, 10, " ").map(i => i.label), ["axis"]);
  assert.deepEqual(h.items(3, 10, " "), []);
  assert.deepEqual(h.items(4), []);
});

test("earlier assignments are case-sensitive, deduplicated and updated after edits", () => {
  const h = fixture("Offset =: 2", "other =: 3", "Offset =: 4", "Of", "Omitted =: 6");
  const items = h.items(3);
  assert.deepEqual(items.map(i => i.label), ["Offset"]);
  assert.equal(items[0].kind, h.kinds.Variable);
  h.change(0, "new =: 2");
  h.change(2, "new =: 4");
  assert.deepEqual(h.items(3), []);
});

test("offers symbolic forms at the cursor and skips numeric literals", () => {
  const h = fixture("A |", "1e3", "A +/");
  assert.deepEqual(h.items(0).map(i => i.label), ["|", "|.", "|:"]);
  assert.deepEqual(h.items(1), []);
  assert.equal(h.items(2)[0].range.start, 3);
});

test("completes registered reductions and their axis modifiers", () => {
  const words = ["numpy_all", "numpy_any", "numpy_argmax", "numpy_argmin", "numpy_count_nonzero",
    "numpy_trapezoid", "scipy_integrate_trapezoid"];
  const h = fixture("numpy_argm", ...words.map(word => word + " "));
  assert.deepEqual(h.items(0).map(i => i.label), ["numpy_argmax", "numpy_argmin"]);
  for (const [i, word] of words.entries()) {
    assert.deepEqual(h.items(i + 1, word.length + 1, " ").map(item => item.label), ["axis"]);
  }
});

test("completes the along-axis gather and offers its conjunction", () => {
  const word = "numpy_take_along_axis";
  const h = fixture("numpy_take_al", word + " ", "numpy_take ");
  assert.deepEqual(h.items(0).map(item => item.label), [word]);
  assert.deepEqual(h.items(1, word.length + 1, " ").map(item => item.label), ["axis"]);
  assert.deepEqual(h.items(2, "numpy_take ".length, " "), []);
});

test("completes predicate words without an axis modifier", () => {
  const h = fixture("numpy_is", "numpy_signbit ", "numpy_logical_n", "numpy_logical_not ");
  assert.deepEqual(h.items(0).map(i => i.label), ["numpy_isfinite", "numpy_isinf", "numpy_isnan", "numpy_isneginf", "numpy_isposinf"]);
  assert.deepEqual(h.items(1, "numpy_signbit ".length, " "), []);
  assert.deepEqual(h.items(2).map(i => i.label), ["numpy_logical_not"]);
  assert.deepEqual(h.items(3, "numpy_logical_not ".length, " "), []);
});


test("completes log1p as a verb without an axis modifier", () => {
  const word = "scipy_special_log1p";
  const h = fixture("scipy_special_log1", word + " ");
  const items = h.items(0);
  assert.deepEqual(items.map(i => i.label), [word]);
  assert.equal(items[0].kind, h.kinds.Function);
  assert.deepEqual(h.items(1, word.length + 1, " "), []);
});

test("completes logit as a verb without an axis modifier", () => {
  const word = "scipy_special_logit";
  const h = fixture("scipy_special_logi", word + " ");
  const items = h.items(0);
  assert.deepEqual(items.map(i => i.label), [word]);
  assert.equal(items[0].kind, h.kinds.Function);
  assert.deepEqual(h.items(1, word.length + 1, " "), []);
});

test("completes i0 spellings as monadic verbs without axis", () => {
  for (const word of ["numpy_i0", "scipy_special_i0"]) {
    const h = fixture(word.slice(0, -1), word + " ");
    const matches = h.items(0).filter(item => item.label === word);
    assert.equal(matches.length, 1);
    assert.equal(matches[0].kind, h.kinds.Function);
    assert.deepEqual(h.items(1, word.length + 1, " "), []);
  }
});

test("completes i0e as a monadic verb without axis", () => {
  const h = fixture("scipy_special_i0e", "scipy_special_i0e ");
  const items = h.items(0);
  assert.deepEqual(items.map(item => item.label), ["scipy_special_i0e"]);
  assert.equal(items[0].kind, h.kinds.Function);
  assert.deepEqual(h.items(1, "scipy_special_i0e ".length, " "), []);
});

test("completes i1 and i1e as distinct monadic verbs without axis", () => {
  const h = fixture("scipy_special_i1", "scipy_special_i1 ", "scipy_special_i1e ");
  const items = h.items(0);
  assert.deepEqual(items.map(item => item.label), ["scipy_special_i1", "scipy_special_i1e"]);
  assert.ok(items.every(item => item.kind === h.kinds.Function));
  assert.deepEqual(h.items(1, "scipy_special_i1 ".length, " "), []);
  assert.deepEqual(h.items(2, "scipy_special_i1e ".length, " "), []);
});
