"""Read the trial's fixed nested-loop declaration, then execute ordinary loops."""


def read(source, words):
    tokens = source.split()
    if len(tokens) != 14:
        raise ValueError("expected an iteration declaration")
    (name, is_, iterate, trial, retry, shrink, until_retry, settled,
     next_, grow, until_done, finished, yield_, report) = tokens
    if not name.isidentifier() or (
        is_, iterate, retry, until_retry, next_, until_done, yield_
    ) != ("is", "iterate", "retry", "until", "next", "until", "yield"):
        raise ValueError("invalid iteration declaration")
    trial, shrink, settled, grow, finished, report = (
        words[word] for word in (trial, shrink, settled, grow, finished, report)
    )

    def run(state):
        while not finished(state):
            candidate = trial(state)
            while not settled(candidate):
                candidate = shrink(candidate)
            state = grow(candidate)
        return report(state)

    return run
