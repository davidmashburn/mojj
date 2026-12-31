"""From checked family coefficients directly to a read-only Moxi document."""
from std.ffi import external_call
from std.sys import argv
from std.testing import assert_equal, assert_true
from mojj.polynomial import CheckedPolynomial
from deferred import Fraction, q
from demo import check_depth, terms_for_display, through, formula, unbound
from moxi import Rect
from moxi_math import MathDocument, MathKind, ScriptSlot, MathLayout, MathSnapshot, parse_math, open_math_font, close_math_font
from moxi_math.view import begin_math_scene, draw_math_readonly


def node(mut doc: MathDocument, kind: MathKind, var children: List[Int]) -> Int:
    if kind == MathKind.ROW and len(children) == 1:
        return children[0]
    var index = doc.add(kind)
    doc.nodes[index].children = children^
    return index


def script(mut doc: MathDocument, base: String, slot: Int, value: Int) -> Int:
    var children = List[Int]([doc.token(base)])
    for i in range(1, ScriptSlot.LEGACY_COUNT):
        children.append(doc.token(String(value)) if slot == i else doc.add(MathKind.HOLE))
    return node(doc, MathKind.SCRIPTS, children^)


def document(base: List[Int], depth: Int, values: List[Optional[Fraction]]) raises -> MathDocument:
    var terms = terms_for_display(base, depth, values)
    var doc = MathDocument()
    doc.nodes.clear()  # Drop the initial placeholder, as Moxi’s own parser does.
    var row = List[Int]()
    for k in range(len(terms) - 1, -1, -1):
        var term = terms[k]
        if term.n == 0:
            continue
        if term.n < 0 or row:
            row.append(doc.token("−" if term.n < 0 else "+"))
        var factors = List[Int]()
        var free = k < depth and (not values or not values[k])
        var magnitude = abs(Int128(term.n))
        if magnitude != 1 or (not free and k == 0):
            factors.append(doc.token(String(magnitude)))
        if free:
            factors.append(doc.token("C") if depth == 1 else script(doc, "C", ScriptSlot.SUB, depth - k))
        if k:
            factors.append(doc.token("x") if k == 1 else script(doc, "x", ScriptSlot.SUPER, k))
        if term.d == 1:
            row.extend(factors^)
        else:
            var top = node(doc, MathKind.ROW, factors^)
            var bottom = doc.token(String(term.d))
            row.append(node(doc, MathKind.FRACTION, [top, bottom]))
    if not row:
        row.append(doc.token("0"))
    var root = node(doc, MathKind.ROW, row^)
    doc.root = root
    doc.validate()
    return doc^


comptime SIZE = 32
comptime LABEL = 180
comptime HEADER = 48
comptime HEIGHT = 128


def measure(doc: MathDocument) raises -> MathSnapshot:
    var text = doc.text()
    var parsed = parse_math(text)
    for part in parsed.nodes:
        assert_true(part.kind != MathKind.ERROR)
    assert_equal(parsed.text(), text)
    print(text)
    var layout = MathLayout()
    layout.publish(doc, SIZE)
    ref snap = layout.snapshot
    assert_true(snap.height < HEIGHT and len(snap.glyphs) > 0)
    for region in snap.regions:
        assert_true(not region.diagnostic and doc.nodes[doc.find_id(region.id)].kind != MathKind.HOLE)
    for glyph in snap.glyphs:
        assert_true(glyph.id != 0)
    var fractions = 0
    for n in doc.nodes:
        if n.kind == MathKind.FRACTION:
            fractions += 1
    assert_equal(len(snap.rules), fractions)
    return snap.copy()


def draw(i: Int, label: String, ascii: String, snap: MathSnapshot, width: Float32) raises:
    var y = Float32(HEADER + i * HEIGHT)
    var title = label
    external_call["sheet_label", NoneType](title.as_c_string_span().ptr(), y, Float32(HEIGHT))
    begin_math_scene(Rect(0, 0, 0, 0))
    draw_math_readonly(snap, Rect(LABEL, y, width, HEIGHT), 1, 0, label, ascii)
    var count = external_call["sheet_draw", Int32](Float32(LABEL), width, Int32(SIZE if i == 0 else 0))
    assert_equal(Int(count), len(snap.glyphs) + len(snap.rules))


def main() raises:
    var args = argv()
    var p = CheckedPolynomial(String(args[1]))
    var depth = Int(args[2])
    var base = p.coefficients()
    check_depth(base, depth)
    var point = q(Int(args[3]), Int(args[4]))
    var initial = List[Fraction]()
    for i in range(5, len(args), 2):
        initial.append(q(Int(args[i]), Int(args[i + 1])))
    var chosen = through(p, depth, point, initial)
    var values = List[Optional[Fraction]]()
    var family = document(base, depth, values)
    for v in chosen.data:
        values.append(Optional[Fraction](v))
    var member = document(chosen.base, depth, values)
    var free_text = unbound(p, depth)
    var fixed_text = formula(chosen)
    open_math_font("assets/math/STIXTwoMath-Regular.otf")
    print(free_text)
    var first = measure(family)
    print(fixed_text)
    var second = measure(member)
    var width = max(first.width, second.width) + 48
    external_call["sheet_begin", NoneType](Int32(width + LABEL + 1), Int32(HEADER + 2 * HEIGHT), Float32(HEADER))
    draw(0, "Family", free_text, first, width)
    draw(1, "Selected member", fixed_text, second, width)
    assert_equal(external_call["sheet_save", Int32](), 1)
    close_math_font()
