"""Dump the actual, unoptimized parser AST; stdin is id<TAB>mode<TAB>source.

Sources escape newlines as \\n. This is inspection, never a replacement evaluator.
"""
from std.memory import bitcast
from mojj._recipes import _RECIPES, _definition_index
from mojj._syntax import Kind, Syntax, parse


def dump_ast(key: StringSlice, ast: Syntax):
    print("P", key, ast.root, ast.part.code,
          ast.error.replace("\n", " ").replace("\t", " "), sep="\t")
    for i in range(1, len(ast.tokens)):
        var token = ast.tokens[i]
        print("T", key, token.part.code, token.kind.code,
              token.node, token.position, sep="\t")
    for i in range(1, len(ast.nodes)):
        var node = ast.nodes[i]
        print("N", key, i, node.kind.code, node.a, node.b, node.c,
              ast.name_at(node.position), node.role.code, sep="\t")
    for i in range(len(ast.numbers)):
        var number = ast.numbers[i]
        print("L", key, i, number.kind.code, number.integer,
              bitcast[DType.uint64](number.real), sep="\t")


def reference_bodies() raises:
    # Read the executable metadata, including its explicit direction. Other
    # recipes can be guarded substitutions or mutually recursive alternatives.
    comptime for i in range(len(_RECIPES)):
        comptime entry = _RECIPES[i]
        comptime if entry.definition:
            comptime assert entry.call == Kind.MONAD
            var target_ast = parse(String(entry.word))
            if _definition_index(target_ast, target_ast.root) != i:
                raise Error("reference flag does not select an executable body: " + String(entry.word))
            print("R", i, "M", entry.word,
                  Int(entry.forwards_axis()), entry.phrase, sep="\t")
            var key = "reference:" + String(i)
            var target = key + ":target"
            var body = key + ":body"
            dump_ast(target, target_ast)
            dump_ast(body, parse(String(entry.phrase)))


def main() raises:
    var content: String
    with open("/dev/stdin", "r") as stream:
        content = stream.read()
    for line in content.split("\n"):
        if line == "":
            continue
        var fields = line.split("\t")
        if len(fields) != 3:
            raise Error("expected three TSV fields: " + String(line))
        if fields[1] == "references":
            reference_bodies()
            continue
        var source = String(fields[2]).replace("\\n", "\n")
        var ast = Syntax(source)
        if fields[1] == "lex":
            ast.tokenize(False)
        else:
            ast = parse(source, session=True)
        dump_ast(fields[0], ast)
