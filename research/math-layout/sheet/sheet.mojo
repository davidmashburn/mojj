"""Publish each formula through Moxi's own editor and read-only scene APIs."""
from std.ffi import external_call
from std.testing import assert_equal, assert_true
from moxi import Rect
from moxi_math import MathEditorState, MathLayout, open_math_font, close_math_font
from moxi_math.view import begin_math_scene, draw_math_content, draw_math_readonly


comptime HEADER = 64
comptime ROW_HEIGHT = 176
comptime LABEL_WIDTH = 210
comptime STEP = 16


def cell_width(size: Float32) -> Float32:
    return 8 * size + 24


def row(index: Int, label: String, source: String, editor: Bool = False) raises:
    var state = MathEditorState(source)
    state.focused = False
    assert_equal(state.document.text(), source)
    var x = Float32(LABEL_WIDTH)
    var y = Float32(HEADER + index * ROW_HEIGHT)
    var title = label
    external_call["sheet_label", NoneType](title.as_c_string_span().ptr(), y, Float32(ROW_HEIGHT))
    for point_size in range(STEP, 3 * STEP + 1, STEP):
        var size = Float32(point_size)
        var cell = Rect(x, y, cell_width(size), ROW_HEIGHT)
        var layout = MathLayout()
        layout.publish(state.document, size)
        ref snap = layout.snapshot
        for region in snap.regions:
            assert_true(not region.diagnostic)
        for glyph in snap.glyphs:
            assert_true(glyph.id != 0)
        assert_true(snap.width < cell.width and snap.height < cell.height)
        if editor:
            begin_math_scene(cell, 1, 0, snap.width, snap.height)
            draw_math_content(snap, state)
        else:
            # Reset scene state before the read-only API appends its region.
            begin_math_scene(Rect(0, 0, 0, 0))
            draw_math_readonly(snap, cell, 1, 0, label, source)
        var expected = len(snap.glyphs) + len(snap.rules) + (2 if editor else 0)
        var count = external_call["sheet_draw", Int32](
            cell.x, cell.width, Int32(point_size if index == 0 else 0)
        )
        assert_equal(Int(count), expected)
        x += cell.width


def main() raises:
    open_math_font("assets/math/STIXTwoMath-Regular.otf")
    var width = Float32(LABEL_WIDTH + 22)
    for point_size in range(STEP, 3 * STEP + 1, STEP):
        width += cell_width(Float32(point_size))
    external_call["sheet_begin", NoneType](Int32(width), Int32(HEADER + 6 * ROW_HEIGHT), Float32(HEADER))
    var holes = "integral(x, ?, ?, x)"
    row(0, "Editor · empty limits", holes, editor=True)
    row(1, "Read-only · empty limits", holes)
    row(2, "Read-only · empty strings", 'integral(x, "", "", x)')
    row(3, "Read-only · token row", "row(∫, x, d, x)")
    row(4, "First family", "row(frac(scripts(x, ?, 2, ?, ?), 2), +, C)")
    row(5, "Second family", "row(frac(scripts(x, ?, 3, ?, ?), 6), +, scripts(C, 1, ?, ?, ?), x, +, scripts(C, 2, ?, ?, ?))")
    assert_equal(external_call["sheet_save", Int32](), 1)
    close_math_font()
