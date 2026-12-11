"""Export an authored scalar tree before invoking the real Mojj extractor.

Input: tab-separated source and variable, one case per line. Output: JSON lines.
Only a small noun-tree vocabulary is in scope; unknown nodes fail closed.
"""
from std.sys import argv
from std.testing import assert_equal

from mojj._syntax import Kind, NumberKind, Part, Syntax, parse
from mojj.polynomial import (
    CheckedPolynomial, _Expansion, DEFAULT_DEGREE, DEFAULT_COEFFICIENT_BUDGET,
)

comptime VARIABLE = "variable"
comptime INTEGER = "integer"
comptime ADD = "add"
comptime SUBTRACT = "subtract"
comptime MULTIPLY = "multiply"
comptime SQUARE = "square"


def quoted(value: String) -> String:
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t") + '"'


def tree(ast: Syntax, index: Int, variable: String) raises -> String:
    var node = ast.nodes[index]
    var prefix = '{"position":' + String(node.position) + ',"kind":'
    if node.kind == Kind.NAME:
        var name = ast.name_at(node.position)
        if name != variable:
            raise Error("export: unexpected variable " + name)
        return prefix + quoted(VARIABLE) + ',"name":' + quoted(name) + '}'
    if node.kind == Kind.LITERAL:
        if node.b != 1 or ast.numbers[node.a].kind == NumberKind.REAL:
            raise Error("export: expected scalar integer literal")
        return prefix + quoted(INTEGER) + ',"value":' + String(ast.numbers[node.a].integer) + '}'
    if node.kind == Kind.DYAD:
        var operator = ast.nodes[node.a]
        var tag: String
        if operator.kind == Kind.PLUS:
            tag = ADD
        elif operator.kind == Kind.MINUS:
            tag = SUBTRACT
        elif operator.kind == Kind.TIMES:
            tag = MULTIPLY
        else:
            raise Error("export: unsupported dyadic operator")
        return prefix + quoted(tag) + ',"left":' + tree(ast, node.b, variable) + ',"right":' + tree(ast, node.c, variable) + '}'
    if node.kind == Kind.MONAD and ast.nodes[node.a].kind == Kind.SQUARE:
        return prefix + quoted(SQUARE) + ',"argument":' + tree(ast, node.b, variable) + '}'
    raise Error("export: unsupported authored node at byte " + String(node.position))


def main() raises:
    var args = argv()
    var content: String
    with open(args[1], "r") as fixtures:
        content = fixtures.read()
    for row in content.split("\n"):
        if row == "":
            continue
        var fields = String(row).split("\t")
        if len(fields) != 2:
            raise Error("export: expected source and variable")
        var source = String(fields[0])
        var variable = String(fields[1])
        var ast = parse(source, True)
        if ast.error != "":
            raise Error(ast.error)
        if ast.part != Part.NOUN:
            raise Error("export: noun trees only in this bounded pilot")
        var root = ast.root
        # Serialize first, then pass precisely this Syntax to the extractor.
        # No coefficients, simplification, or extractor helper enters tree().
        var authored = tree(ast, root, variable)
        var expansion = _Expansion(ast^, variable, DEFAULT_DEGREE, DEFAULT_COEFFICIENT_BUDGET)
        var coefficients = expansion.noun(root)
        assert_equal(coefficients, CheckedPolynomial(source, variable=variable).coefficients())
        var values = String("[")
        for i in range(len(coefficients)):
            if i > 0:
                values += ","
            values += String(coefficients[i])
        values += "]"
        print('{"source":' + quoted(source) + ',"variable":' + quoted(variable) + ',"tree":' + authored + ',"coefficients":' + values + '}')
