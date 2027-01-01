"""Compare runtime lowering under two -I roots.

Run with pixi run mojo run -I src tests/perf/phrase-optimizer/recipe_lowering.mojo
Parsing, output checks and output destruction are outside each timed block.
Times include moving pre-parsed inputs and retaining outputs in reserved lists.
Source ASTs obey the parser's 64-node and depth-16 limits. Shared branches
describe up to 65,536 stages without constructing an oversized source tree.
Compare structural digests as well as timings between builds. No evaluator or
compile-time Expr instantiations are involved, and these are warm-process data.
"""

from std.collections import List
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj._optimizer import _lower
from mojj._recipes import _recipe_index
from mojj._syntax import Kind, MAX_AST_NODES, Syntax, parse


@no_inline
def lower(var ast: Syntax) -> Syntax:
    return _lower(ast^)


def calls(words: String, count: Int) -> String:
    var source = String()
    for _ in range(count):
        source += words + " "
    return source + "samples"


def shared(words: String) -> String:
    var source = "modifier twice f is f of f\n(" + words + ")"
    for _ in range(15):
        source += " twice"
    return source


def stages(ast: Syntax, index: Int, mut memo: List[Int]) -> Int:
    if memo[index]:
        return memo[index]
    var node = ast.nodes[index]
    var count = 1
    if node.kind == Kind.COMPOSE:
        count = stages(ast, node.a, memo) + stages(ast, node.b, memo)
    memo[index] = count
    return count


def stage_count(ast: Syntax) -> Int:
    var memo = List[Int](length=len(ast.nodes), fill=0)
    var root = ast.nodes[ast.root]
    return stages(ast, root.a if root.kind == Kind.MONAD else ast.root, memo)


def digest(ast: Syntax) -> Int:
    # A small deterministic checksum of the actual lowering arrays, including
    # unreachable source nodes retained by _lower. This is not a result oracle.
    var result = ast.root
    for i in range(ast.source.byte_length()):
        result = (result * 257 + ast.byte(i) + 1) % 1000000007
    for node in ast.nodes:
        for field in [node.kind.code, node.position, node.a, node.b, node.c,
                      node.depth, node.role.code, node.bad_monad, node.bad_dyad]:
            result = (result * 257 + field + 1) % 1000000007
    return result


def check_calls(ast: Syntax, recipes: List[Int]) raises:
    if not len(recipes):
        assert_true(ast.nodes[ast.root].kind == Kind.COMPOSE)
        return
    var index = ast.root
    for expected in recipes:
        var node = ast.nodes[index]
        assert_true(node.kind == Kind.MONAD)
        assert_equal(_recipe_index(ast, node.a), expected)
        index = node.b
    assert_true(ast.nodes[index].kind == Kind.NAME)


def run(
    name: String, source: String, recipes: List[Int], expected_stages: Int,
    *, session: Bool = True, reps: Int = 256,
) raises:
    var parsed = parse(source, session)
    assert_equal(parsed.error, "", name)
    var source_nodes = len(parsed.nodes) - 1
    var source_depth = parsed.nodes[parsed.root].depth
    assert_true(source_nodes <= MAX_AST_NODES and source_depth <= 16)
    var expected = lower(parsed^)
    assert_equal(expected.error, "", name)
    check_calls(expected, recipes)
    assert_equal(stage_count(expected), expected_stages, name)
    var expected_digest = digest(expected)
    var output_nodes = len(expected.nodes) - 1
    for block in range(8):
        # Syntax is movable: parse a batch before the clock, then consume it.
        var inputs = List[Syntax](capacity=reps)
        var outputs = List[Syntax](capacity=reps)
        for _ in range(reps):
            var ast = parse(source, session)
            assert_equal(ast.error, "", name)
            inputs.append(ast^)
        var start = perf_counter_ns()
        for _ in range(reps):
            outputs.append(lower(inputs.pop()))
        var elapsed = perf_counter_ns() - start
        for i in range(len(outputs)):
            assert_equal(outputs[i].error, "", name)
            assert_equal(len(outputs[i].nodes) - 1, output_nodes, name)
            assert_equal(digest(outputs[i]), expected_digest, name)
        print(name, block, reps, source_nodes, source_depth, output_nodes,
              expected_stages, expected_digest, elapsed,
              Float64(elapsed) / Float64(reps), sep=",")


def main() raises:
    print("case,block,reps,source_nodes,source_depth,output_nodes,root_stages,digest,total_ns,ns_per_lower")
    run("single_hit", calls("numpy.sqrt numpy.var", 1), [4], 2)
    run("repeated_hits", calls("numpy.sqrt numpy.var", 8), List[Int](length=8, fill=4), 2)
    run("same_head_miss", calls("numpy.sqrt numpy.std", 8), List[Int](length=16, fill=-1), 1)
    run("colliding_head_miss", calls("numpy.logical_not numpy.max", 8), List[Int](length=16, fill=-1), 1)
    run("many_matches", calls("numpy.reciprocal increment numpy.exp numpy.negative "
        + "numpy.sqrt numpy.var numpy.logical_not numpy.all numpy.logical_not "
        + "numpy.logical_not numpy.any numpy.logical_not ravel laminate", 1), [3, 4, 5, 6, 22], 4)
    run("no_candidate", calls("numpy.tanh", 1), [-1], 1)
    run("no_candidate_chain", calls("numpy.tanh", 16), List[Int](length=16, fill=-1), 1)
    # All three behead-headed recipes require rank. Neither a call chain
    # nor an "of" boundary can match one of them.
    run("rank_head_miss", calls("behead", 16), List[Int](length=16, fill=-1), 1)
    var composed = String("numpy.sqrt of numpy.var")
    for _ in range(7):
        composed = "numpy.sqrt of numpy.var of (" + composed + ")"
    run("composition_hits", composed, [], 16, session=False)
    run("shared_no_candidate", shared("numpy.tanh of numpy.tanh"), [], 65536, session=False)
    run("shared_rank_head_miss", shared("behead of behead"), [], 65536, session=False)
    run("shared_same_head_miss", shared("numpy.sqrt of numpy.std"), [], 65536, session=False)
    run("shared_hits", shared("numpy.sqrt of numpy.var"), [], 65536, session=False)
    run("shared_crossing", shared("numpy.var of numpy.sqrt"), [], 65536, session=False)
