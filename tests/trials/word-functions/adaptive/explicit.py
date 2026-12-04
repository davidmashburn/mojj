"""Read a binary split/fold declaration and evaluate it with an explicit stack."""
def read(source, words):
    name, is_, split, left, right, until, stop, yield_, leaf, join, combine = source.split()
    if not name.isidentifier() or (is_, split, until, yield_, join) != ("is", "split", "until", "yield", "join"):
        raise ValueError("invalid split definition")
    left, right, stop, leaf, combine = [words[w] for w in (left, right, stop, leaf, combine)]

    def run(root):
        pending = [root]
        values = []
        while pending:
            node = pending.pop()
            if node is None:
                b = values.pop()
                values.append(combine(values.pop(), b))
            elif stop(node):
                values.append(leaf(node))
            else:
                a, b = left(node), right(node)
                pending.extend([None, b, a])
        return values.pop()

    return run
