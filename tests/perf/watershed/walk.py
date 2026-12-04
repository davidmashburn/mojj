"""Lower the study's grid traversal vocabulary to Mojo, one statement at a time."""

import re

HEADER = """from byte_frontier import ByteFrontier
from std.collections import List


def successor(value: Int) raises -> Int:
    if value == Int.MAX:
        raise Error("label successor exceeds Int range")
    return value + 1


def flood(surface: List[UInt8], seeds: List[Int], width: Int) raises -> List[Int]:
    var labels = seeds.copy()
    var queue = ByteFrontier(len(labels))
"""

NEIGHBORS = """for direction in range(4):
    var {near} = {site}
    if direction == 0 and {site} >= width:
        {near} -= width
    elif direction == 1 and {site} % width > 0:
        {near} -= 1
    elif direction == 2 and {site} % width + 1 < width:
        {near} += 1
    elif direction == 3 and {site} < len(labels) - width:
        {near} += width
    else:
        continue"""

NAME = r"[a-z][a-z0-9]*"


def lower(source):
    lines = [HEADER.rstrip()]
    # Each block has its own pixel variables. Prefixing them isolates Mojo names.
    scopes = [set()]
    pending = None
    for number, raw in enumerate(source.splitlines(), 1):
        if not raw.strip():
            continue
        statement = raw.lstrip(" ")
        spaces = len(raw) - len(statement)
        depth = spaces // 4
        new_block = depth == len(scopes)
        if spaces % 4 or depth > len(scopes) or new_block != (pending is not None):
            raise ValueError(f"line {number}: invalid indentation")
        if pending is not None:
            scopes.append(pending)
        del scopes[depth + 1:]
        pending = None

        def pixel(name):
            if not any(name in scope for scope in scopes):
                raise ValueError(f"line {number}: unknown pixel {name}")
            return f"p_{name}"

        def bind(name, inner=False):
            if any(name in scope for scope in scopes):
                raise ValueError(f"line {number}: pixel {name} already bound")
            if not inner:
                scopes[-1].add(name)
            return f"p_{name}"

        def label(expr):
            match = re.fullmatch(rf"(successor of )?({NAME}) gather labels", expr)
            if not match:
                raise ValueError(f"line {number}: expected label expression")
            value = f"labels[{pixel(match[2])}]"
            return f"successor({value})" if match[1] else value

        if m := re.fullmatch(rf"for ({NAME}) in marked labels", statement):
            child = m[1]
            site = bind(child, inner=True)
            code = f"for {site} in range(len(seeds)):\n    if seeds[{site}] == 0:\n        continue"
            pending = {child}
        elif statement == "while queued":
            code = "while queue.has_items():"
            pending = set()
        elif m := re.fullmatch(rf"({NAME}) =: pop lowest", statement):
            code = f"var {bind(m[1])} = queue.pop()"
        elif m := re.fullmatch(rf"for ({NAME}) in four neighbors of ({NAME})", statement):
            child = m[1]
            code = NEIGHBORS.format(site=pixel(m[2]), near=bind(child, inner=True))
            pending = {child}
        elif statement.startswith("if zero "):
            code = f"if {label(statement[8:])} == 0:"
            pending = set()
        elif m := re.fullmatch(rf"store (.+) at ({NAME})", statement):
            code = f"labels[{pixel(m[2])}] = {label(m[1])}"
        elif m := re.fullmatch(rf"enqueue ({NAME}) by ([0-9]+|({NAME}) gather surface)", statement):
            if m[3]:
                priority = f"surface[{pixel(m[3])}]"
            else:
                value = int(m[2])
                if value > 255:
                    raise ValueError(f"line {number}: priority must fit UInt8")
                priority = f"UInt8({value})"
            code = f"queue.push({pixel(m[1])}, {priority})"
        else:
            raise ValueError(f"line {number}: unknown statement {statement!r}")
        prefix = " " * (4 + spaces)
        lines.extend(prefix + part for part in code.splitlines())
    if pending is not None:
        raise ValueError("expected block body")
    lines.append("    return labels^")
    return "\n".join(lines) + "\n"
