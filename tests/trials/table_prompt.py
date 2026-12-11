"""T2: trial-only named numeric columns over host-loaded Mojo tables.

Run with ``pixi run python3 tests/trials/table_prompt.py``. See table_prompt.md
for the experimental name convention and the remaining host-assisted steps.
"""

from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "bin"))
prompt = runpy.run_path(str(ROOT / "bin/mojj"))
from mojj_modules import Modules
from mojj_prompt import _TOKEN

SALES = '''sku,label,units,price
0012,"Washer, zinc",3,2.50
12,Bolt,1,9.00
0007,"Clip ""A""",2,4.25
0012,,0,2.50
'''
COLUMN_SEPARATOR = "__"
MASK = "hardware and (sales__units greater 0)"
REVENUE = "sum (keep filter (sales__units times sales__price))"
ROW_ORDER = "keep filter (iota tally sales__units)"
EMPTY_MASK = "hardware and (sales__units less 0)"
EMPTY_REVENUE = "sum (none filter (sales__units times sales__price))"


class TableReferenceError(ValueError):
    """A half-open byte range in the authored ASCII right-hand phrase."""

    def __init__(self, message, source, start, end):
        super().__init__(f"{message} at bytes [{start},{end})")
        self.source = source
        self.start = start
        self.end = end


class TablePrompt:
    """Copy referenced columns into temporary nouns, then use the real prompt.

    ``tables`` maps trial names to already loaded Mojo Table variable names.
    It is a host-owned registry, not an API for evaluating host source supplied
    by a prompt user. Dotted references retain their existing module meaning.
    """

    def __init__(self, proc, source_root, tables):
        self.proc = proc
        self.modules = Modules(source_root)
        self.tables = tables

    def submit(self, sentence):
        scope = self.modules.main
        prompt["validate_sentence_text"](sentence)
        command = sentence.split(maxsplit=1)[:1]
        if sentence.startswith(":explain ") or command in (["import"], ["modifier"]):
            return prompt["submit"](self.proc, sentence, self.modules, scope)
        assignment = prompt["parse_prompt_assignment"](sentence, scope)
        source = sentence
        if assignment:
            local, source = assignment.groups()
            if COLUMN_SEPARATOR in local:
                raise ValueError("the table trial reserves '__' in assignment targets")
            source = source.strip()

        temporary = []
        try:
            for match in _TOKEN.finditer(source):
                token = match[0]
                if (match.lastgroup != "word" or "." in token
                        or COLUMN_SEPARATOR not in token or token in temporary):
                    continue
                table, _, column = token.partition(COLUMN_SEPARATOR)
                if table not in self.tables:
                    raise TableReferenceError("unknown table: " + table, source,
                                              match.start(), match.start() + len(table))
                start = match.start() + len(table) + len(COLUMN_SEPARATOR)
                action = (f'env.assign({json.dumps(token)}, '
                          f'{self.tables[table]}.column({json.dumps(column)}).as_noun())')
                try:
                    prompt["exchange"](self.proc, f'try:\n    {action}\nexcept e:\n'
                                       f'    print("{prompt["ERROR"]}", e, sep="")')
                except ValueError as error:
                    raise TableReferenceError(str(error), source, start, match.end()) from error
                temporary.append(token)
            prompt["submit"](self.proc, sentence, self.modules, scope)
        finally:
            if temporary:
                prompt["exchange"](self.proc, "\n".join(
                    f'env.forget({json.dumps(name)})' for name in temporary))


def exercise(proc, source_root):
    def host(code):
        return prompt["exchange"](proc, code)

    trial = TablePrompt(proc, source_root, {"sales": "sales"})

    def phrase(sentence, expected=None):
        stream = StringIO()
        with redirect_stdout(stream):
            trial.submit(sentence)
        observed = stream.getvalue().strip()
        if expected is not None and observed != expected:
            raise AssertionError(f"{sentence} returned {observed!r}, expected {expected!r}")
        if not sentence.startswith(":explain "):
            print(f"{sentence}\n{observed}".rstrip(), flush=True)
        return observed

    def reference_error(sentence, message, name):
        try:
            phrase(sentence)
        except TableReferenceError as error:
            assert message in str(error), error
            assert error.source[error.start:error.end] == name, error
            assert error.start == error.source.index(name), error
            print(str(error), flush=True)
            return error.source
        raise AssertionError(f"{sentence} should have failed")

    for sentence, expected in (
        ("sales.units is missing__units", "qualified definitions are reserved"),
        ("sales.units =: missing__units", "qualified definitions are reserved"),
        ("é missing__units", "expected an ASCII Mojj phrase"),
    ):
        try:
            phrase(sentence)
        except ValueError as error:
            assert expected in str(error), error
        else:
            raise AssertionError(f"expected prompt validation failure for {sentence!r}")

    try:
        phrase("sales__units =: 0")
    except ValueError as error:
        assert "reserves '__'" in str(error), error
    else:
        raise AssertionError("column aliases must be read-only in the trial")

    host("from mojj._session import Session, assign_phrase, evaluate, display, validate_name, validate_modifier\n"
         "from mojj import Noun\nfrom std.testing import assert_equal, assert_raises\nvar env = Session()")
    host("from mojj.tables import parse_csv, convert, KeyDictionary, TextColumn, Column, ColumnType, SchemaField")
    host(f"var raw = parse_csv({json.dumps(SALES)})")
    host('var sales = convert(raw, [SchemaField("sku", ColumnType.TEXT), '
         'SchemaField("label", ColumnType.TEXT), SchemaField("units", ColumnType.INT), '
         'SchemaField("price", ColumnType.FLOAT64)])')
    host('var family = KeyDictionary(TextColumn(["0007","0012","12"]), '
         'Column(TextColumn(["hardware","hardware","special"])))')
    host('var families = family.lookup(sales.column("sku").as_text()).as_text()')
    host('env.assign("hardware", families.equal("hardware"))')

    phrase("keep =: " + MASK, "")
    phrase("keep", "[True, False, True, False]")
    phrase("keptRows =: " + ROW_ORDER, "")
    phrase("keptRows", "[0, 2]")
    phrase("keep filter sales__units", "[3, 2]")
    phrase("keep filter sales__price", "[2.5, 4.25]")
    phrase("revenue =: " + REVENUE, "")
    phrase("revenue", "16.0")

    # Library selection is an oracle only; it supplies no prompt inputs.
    host('var selected = sales.rows_where(env.lookup("keep"))')
    host('assert_equal(selected.row_count(), 2)\n'
         'assert_equal(selected.column("sku").as_text().at(0), "0012")\n'
         'assert_equal(selected.column("sku").as_text().at(1), "0007")\n'
         'assert_equal(selected.column("label").as_text().at(0), "Washer, zinc")\n'
         'assert_equal(selected.column("label").as_text().at(1), "Clip \\"A\\"")')

    phrase("none =: " + EMPTY_MASK, "")
    phrase("none", "[False, False, False, False]")
    phrase("none filter sales__units", "[]")
    phrase("none filter sales__price", "[]")
    phrase("emptyRevenue =: " + EMPTY_REVENUE, "")
    phrase("emptyRevenue", "0.0")
    host('assert_equal(sales.rows_where(env.lookup("none")).row_count(), 0)')

    unknown_table = reference_error("sum (missing__units)", "unknown table: missing", "missing")
    unknown_column = reference_error("bad =: sum (sales__units times sales__missing)",
                                     "unknown table column: missing", "missing")
    assert "bad" not in trial.modules.main.bindings
    reference_error("sales__label", "text columns cannot be coerced", "label")
    # No temporary aliases survive success or a partially resolved failure.
    host('with assert_raises(contains="undefined name"):\n    _ = env.lookup("sales__units")')
    phrase("revenue", "16.0")

    # The same table name can still name a module: dots remain module access.
    phrase("import sales", "")
    phrase("sales.units", "99")
    phrase("sales.extra__name", "7")
    phrase("sales__units", "[3, 1, 2, 0]")
    try:
        phrase("sales.missing")
    except ValueError as error:
        assert str(error) == "undefined module member: sales.missing", error
    else:
        raise AssertionError("an unknown module member should have failed")

    for source in (MASK, ROW_ORDER, REVENUE, EMPTY_MASK, EMPTY_REVENUE,
                   unknown_table, unknown_column, "sales.units"):
        tree = json.loads(phrase(":explain " + source))
        assert tree["source"] == source, tree
        if source == "sales.units":
            assert tree["groups"] == [], tree
        else:
            assert tree["groups"][-1][1:] == [0, len(source)], tree
        for match in _TOKEN.finditer(source):
            if match.lastgroup == "word" and (COLUMN_SEPARATOR in match[0] or "." in match[0]):
                assert ["noun", match.start(), match.end()] in tree["tokens"], tree
        print(f"Explain preserved {source!r}", flush=True)

    # Column access is late-bound to the real host table, not a saved export.
    host('sales = sales.rows_at(Noun(List[Int]([2, 0, 3, 1])))')
    phrase("sales__units", "[2, 3, 0, 1]")
    phrase("sales__price", "[4.25, 2.5, 2.5, 9.0]")
    phrase("revenue", "16.0")


def main():
    with tempfile.TemporaryDirectory(prefix="mojj-table-prompt-") as directory:
        source_root = Path(directory)
        (source_root / "sales.mojj").write_text("units is 99\nextra__name is 7\n")
        with subprocess.Popen(["pixi", "run", "mojo", "repl"], cwd=ROOT / "src",
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True, errors="replace") as proc:
            try:
                exercise(proc, source_root)
            finally:
                proc.stdin.write(":quit\n")
                proc.stdin.close()
                proc.stdout.read()


if __name__ == "__main__":
    main()
