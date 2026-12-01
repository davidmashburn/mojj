#!/usr/bin/env python3
"""Generate a matched, strict-Float64 Mojo benchmark from the retained corpus."""

import json
from pathlib import Path

HERE = Path(__file__).resolve().parent


def reference_body(name):
    short = name.split(".")[-1]
    maps = {
        "positive": "v", "negative": "-v", "square": "v * v",
        "sqrt": "sqrt(v)", "absolute": "abs(v)",
        "sign": "(1.0 if v > 0.0 else (-1.0 if v < 0.0 else 0.0))",
        "reciprocal": "1.0 / v", "exp": 'llvm_intrinsic["llvm.exp.f64", Float64](v)',
        "log": 'llvm_intrinsic["llvm.log.f64", Float64](v)',
        "sin": 'llvm_intrinsic["llvm.sin.f64", Float64](v)',
        "cos": 'llvm_intrinsic["llvm.cos.f64", Float64](v)',
        "tan": 'llvm_intrinsic["llvm.tan.f64", Float64](v)',
        "floor": "floor(v)", "ceil": "ceil(v)",
    }
    for word, libm in [("sinh", "sinh"), ("cosh", "cosh"), ("tanh", "tanh"),
                       ("arcsinh", "asinh"), ("arctan", "atan"), ("arccosh", "acosh"),
                       ("arcsin", "asin"), ("arccos", "acos"), ("arctanh", "atanh")]:
        maps[word] = f'external_call["{libm}", Float64](v)'
    if short == "expit":
        maps[short] = '1.0 / (1.0 + llvm_intrinsic["llvm.exp.f64", Float64](-v))'
    if short in maps:
        source = "a" if short in {"arcsin", "arccos", "arctanh", "expit"} else "x"
        dtype, fill = ("Int", "0") if short in {"floor", "ceil"} else ("Float64", "0.0")
        expr = f"Int({maps[short]})" if dtype == "Int" else maps[short]
        finish = "owned_ints(output^)" if dtype == "Int" else "Noun.from_owned_float64(output^)"
        return f'''var output = List[{dtype}](length=len(data.{source}), fill={fill})
for i in range(len(data.{source})):
    var v = data.{source}[i]
    output[i] = {expr}
return {finish}'''
    dyads = {
        "add": "a + b", "subtract": "a - b", "multiply": "a * b", "divide": "a / b",
        "power": 'llvm_intrinsic["llvm.pow.f64", Float64](a, b)',
        "remainder": "a - b * floor(a / b)",
        "minimum": "min(a, b)", "maximum": "max(a, b)",
        "equal": "a == b", "not_equal": "a != b", "less": "a < b",
        "greater": "a > b", "less_equal": "a <= b", "greater_equal": "a >= b",
    }
    if short in dyads:
        is_bool = short in {"equal", "not_equal", "less", "greater", "less_equal", "greater_equal"}
        dtype, fill = ("Bool", "False") if is_bool else ("Float64", "0.0")
        finish = "owned_bools(output^)" if is_bool else "Noun.from_owned_float64(output^)"
        return f'''var output = List[{dtype}](length=len(data.x), fill={fill})
for i in range(len(data.x)):
    var a = data.x[i]
    var b = data.y[i]
    output[i] = {dyads[short]}
return {finish}'''
    if short in {"sum", "mean", "min", "max", "prod"}:
        expr = {"sum": "v + total", "mean": "v + total", "min": "min(v, total)",
                "max": "max(v, total)", "prod": "v * total"}[short]
        end = "total / Float64(len(data.x))" if short == "mean" else "total"
        return f'''var total = data.x[len(data.x) - 1]
for step in range(1, len(data.x)):
    var v = data.x[len(data.x) - 1 - step]
    total = {expr}
return Noun({end})'''
    if short in {"dot", "inner", "matmul"}:
        return '''var i = len(data.x) - 1
var total = data.x[i] * data.y[i]
while i > 0:
    i -= 1
    total = data.x[i] * data.y[i] + total
return Noun(total)'''
    if short in {"cumsum", "cumprod"}:
        op = "+" if short == "cumsum" else "*"
        return f'''var output = List[Float64](length=len(data.x), fill=0.0)
for end in range(len(data.x)):
    var total = data.x[end]
    for step in range(1, end + 1):
        total = data.x[end - step] {op} total
    output[end] = total
return Noun.from_owned_float64(output^)'''
    if short == "diff":
        return '''var output = List[Float64](length=len(data.x) - 1, fill=0.0)
for i in range(len(output)):
    output[i] = data.x[i + 1] - data.x[i]
return Noun.from_owned_float64(output^)'''
    if short == "ptp":
        return '''var low = data.x[0]
var high = low
for i in range(1, len(data.x)):
    low = min(low, data.x[i])
    high = max(high, data.x[i])
return Noun(high - low)'''
    if short in {"var", "std"}:
        finish = "sqrt(total / Float64(len(data.x)))" if short == "std" else "total / Float64(len(data.x))"
        return f'''var mean = data.x[len(data.x) - 1]
for step in range(1, len(data.x)):
    mean = data.x[len(data.x) - 1 - step] + mean
mean /= Float64(len(data.x))
var delta = data.x[len(data.x) - 1] - mean
var total = delta * delta
for step in range(1, len(data.x)):
    delta = data.x[len(data.x) - 1 - step] - mean
    total = delta * delta + total
return Noun({finish})'''
    if short in {"flip", "roll"}:
        index = "len(data.x) - 1 - i" if short == "flip" else "(i + 1) % len(data.x)"
        return f'''var output = List[Float64](length=len(data.x), fill=0.0)
for i in range(len(output)):
    output[i] = data.x[{index}]
return Noun.from_owned_float64(output^)'''
    if short in {"ravel", "reshape", "transpose", "take"}:
        indices = [0, 2] if short == "take" else ([0, 2, 1, 3] if short == "transpose" else [0, 1, 2, 3])
        body = f"var output = List[Float64](length={len(indices)}, fill=0.0)\n"
        body += "\n".join(f"output[{i}] = data.x[{j}]" for i, j in enumerate(indices))
        body += "\nvar result = Noun.from_owned_float64(output^)"
        if short in {"reshape", "transpose"}:
            body += "\nresult.set_shape([2, 2])"
        return body + "\nreturn result^"
    if short == "arange":
        return '''var output = List[Int](length=4, fill=0)
for i in range(4):
    output[i] = i
var result = Noun(0)
result.rank = VECTOR_RANK
result.int_values = output^
return result^'''
    if short == "concatenate":
        return '''var output = List[Float64](length=2 * len(data.x), fill=0.0)
for i in range(len(data.x)):
    output[i] = data.x[i]
    output[len(data.x) + i] = data.y[i]
return Noun.from_owned_float64(output^)'''
    if short in {"norm", "euclidean", "sqeuclidean", "cityblock", "chebyshev"}:
        value = "data.x[i]" if short == "norm" else "data.x[i] - data.y[i]"
        term = "abs(v)" if short in {"cityblock", "chebyshev"} else "v * v"
        combine = "max(term, total)" if short == "chebyshev" else "term + total"
        end = "sqrt(total)" if short in {"norm", "euclidean"} else "total"
        return f'''var i = len(data.x) - 1
var v = {value}
var total = {term}
while i > 0:
    i -= 1
    v = {value}
    var term = {term}
    total = {combine}
return Noun({end})'''
    if short in {"trapezoid", "cumulative_trapezoid"}:
        if short == "trapezoid":
            return '''var i = len(data.x) - 2
var total = (data.x[i] + data.x[i + 1]) / 2.0
while i > 0:
    i -= 1
    total = (data.x[i] + data.x[i + 1]) / 2.0 + total
return Noun(total)'''
        return '''var output = List[Float64](length=len(data.x) - 1, fill=0.0)
for end in range(len(output)):
    var total = (data.x[end] + data.x[end + 1]) / 2.0
    for step in range(1, end + 1):
        var i = end - step
        total = (data.x[i] + data.x[i + 1]) / 2.0 + total
    output[end] = total
return Noun.from_owned_float64(output^)'''
    if short in {"gmean", "hmean"}:
        term = 'llvm_intrinsic["llvm.log.f64", Float64](data.x[i])' if short == "gmean" else "1.0 / data.x[i]"
        end = 'llvm_intrinsic["llvm.exp.f64", Float64](total / Float64(len(data.x)))' if short == "gmean" else "1.0 / (total / Float64(len(data.x)))"
        return f'''var i = len(data.x) - 1
var total = {term}
while i > 0:
    i -= 1
    total = {term} + total
return Noun({end})'''
    raise ValueError(name)


def indent(body, width=4):
    return "\n".join(" " * width + line for line in body.splitlines())


def recorded_body(value, name):
    shape = []
    flat = value
    while isinstance(flat, list):
        shape.append(len(flat))
        flat = flat[0] if flat else 0.0
    def flatten(part):
        if isinstance(part, list):
            return [x for child in part for x in flatten(child)]
        return [part]
    if not shape:
        return f"return Noun(Float64({value!r}))"
    values = flatten(value)
    dtype = "Bool" if isinstance(values[0], bool) else ("Int" if isinstance(values[0], int) else "Float64")
    if name in {"numpy.floor", "numpy.ceil"}:
        dtype = "Int"
        values = [int(item) for item in values]
    literals = ", ".join(str(item) for item in values)
    body = f"var values: List[{dtype}] = [{literals}]\nvar result = Noun(values)"
    if len(shape) > 1:
        body += f"\nresult.set_shape({shape})"
    return body + "\nreturn result^"


def generate(destination, case_limit=None):
    cases = json.loads((HERE / "cases.json").read_text())
    if case_limit:
        cases = cases[:case_limit]
    functions, calls = [], []
    for case_id in cases:
        i = case_id["id"]
        functions.append(f'''@no_inline
def hand_{i}(data: Fixture) raises -> Noun:
{indent(reference_body(case_id['name']))}

def recorded_{i}() raises -> Noun:
{indent(recorded_body(case_id['expected'], case_id['name']))}

@no_inline
def before_{i}(env: BeforeSession) raises -> BeforeNoun:
    return before_evaluate[{json.dumps(case_id['phrase'])}](env)

@no_inline
def after_{i}(env: Session) raises -> Noun:
    return evaluate[{json.dumps(case_id['phrase'])}](env)
''')
        calls.append(f'    run_case[{i}]({json.dumps(case_id["name"])}, size, samples, target_ns)')
    dispatch = []
    for kind, result in [("hand", "Noun"), ("before", "BeforeNoun"), ("after", "Noun")]:
        argtype = "Fixture" if kind == "hand" else ("BeforeSession" if kind == "before" else "Session")
        dispatch.append(f"def {kind}[case_id: Int](data: {argtype}) raises -> {result}:\n")
        for index, case_id in enumerate(cases):
            dispatch.append(f'    {"comptime if" if index == 0 else "elif"} case_id == {case_id["id"]}:\n        return {kind}_{case_id["id"]}(data)\n')
        dispatch.append('    else:\n        raise Error("unknown benchmark case_id")\n')
    dispatch.append("def recorded[case_id: Int]() raises -> Noun:\n")
    for index, case_id in enumerate(cases):
        dispatch.append(f'    {"comptime if" if index == 0 else "elif"} case_id == {case_id["id"]}:\n        return recorded_{case_id["id"]}()\n')
    dispatch.append('    else:\n        raise Error("unknown recorded case_id")\n')
    template = (HERE / "harness.mojo.in").read_text()
    template = template.replace("# GENERATED_FUNCTIONS", "\n".join(functions))
    template = template.replace("# GENERATED_DISPATCH", "\n".join(dispatch))
    template = template.replace("# GENERATED_CALLS", "\n".join(calls))
    Path(destination).write_text(template)


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--case-limit", type=int)
    args = parser.parse_args()
    generate(args.destination, args.case_limit)
