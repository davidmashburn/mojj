"""Dump the actual, unoptimized parser AST; stdin is id<TAB>mode<TAB>source.

Sources escape newlines as \\n. This is inspection, never a replacement evaluator.
"""
from std.memory import bitcast
from mojj._recipes import _BODIES, _definition_index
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
    comptime for i in range(len(_BODIES)):
        comptime entry = _BODIES[i]
        var target_ast = parse(String(entry.word))
        if _definition_index(target_ast, target_ast.root, entry.call) != i:
            raise Error("reference word does not select its registered body: " + String(entry.word))
        var phrases = String(entry.phrase)
        if entry.integral_phrase:
            phrases += "\t" + String(entry.integral_phrase.value())
        if entry.boolean_phrase:
            if not entry.integral_phrase:
                raise Error("Bool overrides need an integral definition")
            phrases += "\t" + String(entry.boolean_phrase.value())
        var forwards = target_ast.nodes[target_ast.root].kind.accepts_axis() and (
            _definition_index(target_ast, target_ast.root, entry.call, inherited_axis=True) == i
        )
        print("R", i, "M" if entry.call == Kind.MONAD else "D", entry.word,
              Int(forwards), Int(entry.paired_bits()), phrases, sep="\t")
        var key = "reference:" + String(i)
        var target = key + ":target"
        var body = key + ":body"
        dump_ast(target, target_ast)
        dump_ast(body, parse(String(entry.phrase)))
        if entry.integral_phrase:
            dump_ast(key + ":integral", parse(String(entry.integral_phrase.value())))
        if entry.boolean_phrase:
            dump_ast(key + ":boolean", parse(String(entry.boolean_phrase.value())))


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
