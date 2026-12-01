"""Exercise host-loaded sales data through the real Mojj prompt and Explain."""

from pathlib import Path
import json
import runpy
import subprocess
import sys
from contextlib import redirect_stdout
from io import StringIO

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "bin"))
prompt = runpy.run_path(str(ROOT / "bin/mojj"))

SALES = '''sku,label,units,price
0012,"Washer, zinc",3,2.50
12,Bolt,1,9.00
0007,"Clip ""A""",2,4.25
0012,,0,2.50
'''
MASK = "hardware and (units greater 0)"
REVENUE = "sum (units times price)"


def exercise(proc):
    def host(code):
        prompt["exchange"](proc, code)
    bindings = {}

    def phrase(sentence, expected=None):
        stream = StringIO()
        with redirect_stdout(stream):
            prompt["submit"](proc, sentence, bindings)
        observed = stream.getvalue().strip()
        if expected is not None and observed != expected:
            raise AssertionError(f"{sentence} returned {observed!r}, expected {expected!r}")
        print(f"{sentence}\n{observed}".rstrip())

    host("from mojj._session import Session, assign_phrase, evaluate, display\nvar env = Session()")
    host("from mojj.tables import parse_csv, convert, KeyDictionary, TextColumn, Column, ColumnType, SchemaField")
    host(f"var raw = parse_csv({json.dumps(SALES)})")
    host('var sales = convert(raw, [SchemaField("sku", ColumnType.TEXT), '
         'SchemaField("label", ColumnType.TEXT), SchemaField("units", ColumnType.INT), '
         'SchemaField("price", ColumnType.FLOAT64)])')
    host('var family = KeyDictionary(TextColumn(["0007","0012","12"]), '
         'Column(TextColumn(["hardware","hardware","special"])))')
    host('var families = family.lookup(sales.column("sku").as_text()).as_text()')
    host('env.assign("hardware", families.equal("hardware"))')
    host('env.assign("units", sales.column("units").as_noun())')
    phrase("keep =: " + MASK)
    phrase("keep", "[True, False, True, False]")
    host('var selected = sales.rows_where(env.lookup("keep"))')
    host('env.assign("units", selected.column("units").as_noun())')
    host('env.assign("price", selected.column("price").as_noun())')
    phrase("revenue =: " + REVENUE)
    phrase("revenue", "16.0")


def main():
    with subprocess.Popen(["pixi", "run", "mojo", "repl"], cwd=ROOT / "src",
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, text=True, errors="replace") as proc:
        try:
            exercise(proc)
        finally:
            proc.stdin.write(":quit\n")
            proc.stdin.close()
            proc.stdout.read()
    for sentence in (MASK, REVENUE):
        result = subprocess.run([ROOT / "bin/mojj", "explain", sentence], cwd=ROOT,
                                capture_output=True, text=True, check=True)
        tree = json.loads(result.stdout)
        if tree["source"] != sentence or tree["groups"][-1][1:] != [0, len(sentence)]:
            raise AssertionError(tree)
        print(f"Explain accepted {sentence!r}")


if __name__ == "__main__":
    main()
