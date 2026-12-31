"""Measure notation with the native font and layout, without opening a window."""
from std.testing import assert_equal, assert_true
from moxi_math import MathFont, MathLayout, MathKind, MathSnapshot, open_math_font, close_math_font, parse_math

comptime NARROW = 120

def measure(label: String, source: String, expected_holes: Int, size: Float32) raises -> MathSnapshot:
    var doc = parse_math(source)
    assert_true(doc.nodes[doc.root].kind != MathKind.ERROR, source)
    assert_equal(doc.text(), source)
    if label == "tokens":
        assert_true(doc.nodes[doc.root].kind == MathKind.ROW)
    if doc.nodes[doc.root].kind == MathKind.INTEGRAL:
        for slot in range(1, 3):
            assert_true(doc.slot_exists(doc.root, slot))
    var layout = MathLayout()
    layout.publish(doc, size)
    ref snap = layout.snapshot
    var font = MathFont()
    var holes = 0
    var stops = 0
    for region in snap.regions:
        assert_true(not region.diagnostic, source)
        var rect = region.bounds
        assert_true(rect.x >= -1 and rect.y >= -1)
        assert_true(rect.x + rect.width <= snap.width + 1)
        assert_true(rect.y + rect.height <= snap.height + 1)
        if doc.nodes[doc.find_id(region.id)].kind == MathKind.HOLE:
            holes += 1
            assert_true(rect.width > 0 and rect.height > 0)
            for caret in snap.carets:
                if caret.position.id == region.id:
                    stops += 1
    for line in snap.rules:
        assert_true(line.x >= -1 and line.y >= -1)
        assert_true(line.x + line.width <= snap.width + 1)
        assert_true(line.y + line.height <= snap.height + 1)
    assert_equal(holes, expected_holes)
    assert_equal(stops, 3 * expected_holes)
    for glyph in snap.glyphs:
        assert_true(glyph.id != 0)
        var left = glyph.x + font.metric(glyph.id, glyph.size, 3)
        assert_true(left >= -1 and left + font.metric(glyph.id, glyph.size, 4) <= snap.width + 1)
        assert_true(glyph.y - font.metric(glyph.id, glyph.size, 1) >= -1)
        assert_true(glyph.y + font.metric(glyph.id, glyph.size, 2) <= snap.height + 1)
    print(label, size, snap.width, snap.height, snap.baseline, len(snap.glyphs),
          len(snap.rules), holes, stops, snap.width <= NARROW, sep="|")
    return snap.copy()

def main() raises:
    open_math_font("assets/math/STIXTwoMath-Regular.otf")
    var short = parse_math("integral(x, x)")
    assert_true(short.nodes[short.root].kind == MathKind.ERROR)
    print("label|size|width|height|baseline|glyphs|rules|holes|hole carets|fits 120")
    var font = MathFont()
    var placeholder = font.glyph(0x25A1)
    assert_true(placeholder != 0)
    for n in range(16, 49, 16):
        var size = Float32(n)
        var fraction = measure("fraction", "frac(scripts(x, ?, 2, ?, ?), 2)", 0, size)
        var family = measure("family", "row(frac(scripts(x, ?, 2, ?, ?), 2), +, C)", 0, size)
        var twice = measure("twice", "row(frac(scripts(x, ?, 3, ?, ?), 6), +, scripts(C, 1, ?, ?, ?), x, +, scripts(C, 2, ?, ?, ?))", 0, size)
        var grouped = measure("grouped", 'scripts(group("(", ")", row(x, +, 1)), ?, 2, ?, ?)', 0, size)
        var bounded = measure("bounded", "integral(x, 0, 1, x)", 0, size)
        var holes = measure("holes", "integral(x, ?, ?, x)", 2, size)
        var tokens = measure("tokens", "row(∫, x, d, x)", 0, size)
        var blanks = measure("blanks", 'integral(x, "", "", x)', 0, size)
        assert_equal(len(fraction.rules), 1)
        assert_equal(len(family.rules), 1)
        assert_equal(len(twice.rules), 1)
        for alternative in [holes, blanks]:
            assert_equal(alternative.width, bounded.width)
            assert_equal(alternative.height, bounded.height)
            assert_equal(alternative.baseline, bounded.baseline)
        var squares = 0
        for glyph in blanks.glyphs:
            if glyph.id == placeholder:
                squares += 1
        assert_equal(squares, 2)
        assert_true(tokens.height < holes.height)
        assert_equal(len(tokens.glyphs), 4)
        assert_equal(len(tokens.regions), 5)
        if n == 32:
            assert_true(family.width <= NARROW and twice.width > NARROW)
            assert_true(grouped.width > NARROW)
        if n == 16:
            assert_true(twice.width <= NARROW and grouped.width <= NARROW)
    close_math_font()
