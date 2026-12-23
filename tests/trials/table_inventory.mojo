"""Find great-fit prepared dyads by joining the two inventory CSVs."""

from std.testing import assert_equal, assert_raises
from mojj._session import Session, evaluate
from mojj.tables import KeyDictionary, Table, TextColumn, parse_csv

comptime GREAT = "great"
comptime DYAD_ONLY = "dyad"
comptime BOTH = "both"


def read_table(path: String) raises -> Table:
    with open(path, "r") as source:
        return parse_csv(source.read())


def select_names(census: Table, words: Table) raises -> TextColumn:
    var fit = KeyDictionary(census.column("api").as_text(), census.column("fit"))
    var env = Session()
    env.assign("unnamed", words.column("qualified").as_text().equal(""))
    var named = words.rows_where(evaluate["not unnamed"](env))
    var names = named.column("qualified").as_text()
    var roles = named.column("prepared_named").as_text()
    env.assign("goodFit", fit.lookup(names).as_text().equal(GREAT))
    env.assign("binaryOnly", roles.equal(DYAD_ONLY))
    env.assign("either", roles.equal(BOTH))
    var keep = evaluate["goodFit and (binaryOnly or either)"](env)
    return named.rows_where(keep).column("qualified").as_text()


def main() raises:
    var census = read_table("docs/inventory/scientific.csv")
    var words = read_table("docs/inventory/qualified-words.csv")
    var selected = select_names(census, words)
    var expected: List[String] = [
        "numpy.add", "numpy.divide", "numpy.maximum", "numpy.minimum",
        "numpy.multiply", "numpy.power", "numpy.subtract",
    ]
    assert_equal(len(selected), len(expected))
    for i in range(len(expected)):
        assert_equal(selected.at(i), expected[i])
        print(selected.at(i))

    # Equal leaf names remain distinct. Keep query order and repeated hits.
    var tiny = parse_csv("api,fit\na.x,great\nb.x,middle\nc.y,great\n")
    var sample = parse_csv(
        "qualified,prepared_named\nc.y,both\n,not_phrase\nb.x,dyad\na.x,dyad\nc.y,dyad\na.x,monad\n"
    )
    var hits = select_names(tiny, sample)
    assert_equal(len(hits), 3)
    assert_equal(hits.at(0), "c.y")
    assert_equal(hits.at(1), "a.x")
    assert_equal(hits.at(2), "c.y")
    assert_equal(len(select_names(tiny, parse_csv("qualified,prepared_named\n,not_phrase\n"))), 0)
    with assert_raises(contains="unknown dictionary key at query position 1"):
        _ = select_names(tiny, parse_csv("qualified,prepared_named\na.x,dyad\nx,monad\n"))
    with assert_raises(contains="duplicate dictionary key"):
        _ = select_names(parse_csv("api,fit\na.x,great\na.x,great\n"), sample)
