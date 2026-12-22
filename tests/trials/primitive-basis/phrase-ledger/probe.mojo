"""Dump the actual, unoptimized parser AST; stdin is id<TAB>mode<TAB>source.

Sources escape newlines as \\n. This is inspection, never a replacement evaluator.
"""
from std.memory import bitcast
from mojj._syntax import Syntax, parse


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
        var source = String(fields[2]).replace("\\n", "\n")
        var ast = Syntax(source)
        if fields[1] == "lex":
            ast.tokenize(False)
        else:
            ast = parse(source, session=True)
        print("P", fields[0], ast.root, ast.part.code,
              ast.error.replace("\n", " ").replace("\t", " "), sep="\t")
        for i in range(1, len(ast.tokens)):
            var token = ast.tokens[i]
            print("T", fields[0], token.part.code, token.kind.code,
                  token.node, token.position, sep="\t")
        for i in range(1, len(ast.nodes)):
            var node = ast.nodes[i]
            print("N", fields[0], i, node.kind.code, node.a, node.b, node.c,
                  ast.name_at(node.position), node.role.code, sep="\t")
        for i in range(len(ast.numbers)):
            var number = ast.numbers[i]
            print("L", fields[0], i, number.kind.code, number.integer,
                  bitcast[DType.uint64](number.real), sep="\t")
