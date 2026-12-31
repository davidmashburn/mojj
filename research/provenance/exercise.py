"""Start the real prompt and submit sentences through its own driver hook."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import json
import os
import pickle
import runpy
import sys

root = Path(sys.argv[1])
os.environ["PATH"] = str(root) + os.pathsep + os.environ["PATH"]
sys.path.insert(0, str(root / "bin"))
prompt = runpy.run_path(str(root / "bin/mojj"))


FAILURES = {
    ":explain rate derivative": "at byte 5: derivative requires a verb operand",
    ":explain --definition slope": "no authored verb definition: slope",
    ":explain --definition unsure": "no authored verb definition: unsure",
    "speed is floor derivative": "at byte 0: derivative does not support 'floor'",
}
VALUES = {
    "speed 3": "6.0", "alias 3": "6.0", "tangent 3": "6.0", "woods.frozen 3": "6.0",
    "rate derivative 3": "2.0", "rate slope 3": "2.0", "woods.rate woods.slope 3": "2.0",
    "rate": "11", "f": "9",
}
SOURCES = {
    "speed": ("rate derivative", "(square) derivative"),
    "alias": ("speed", "(square) derivative"),
    "tangent": ("rate slope", "modifier slope f is f derivative\n(square) slope"),
    "woods.frozen": ("rate slope", "modifier woods.slope f is f derivative\n(square) woods.slope"),
}


def check_response(sentence, text):
    assert sentence not in FAILURES, sentence
    if sentence == ":explain unsure":
        assert json.loads(text) == {"source": "unsure", "tokens": [["noun", 0, 6]], "groups": []}
    elif sentence.startswith(":explain "):
        name = sentence.split()[-1]
        authored, resolved = SOURCES[name]
        if "--definition" in sentence:
            expected = f"{name} is {authored}\n  bound as " + resolved.replace("\n", "\n    ")
            assert text == expected, repr(text)
        else:
            i, end = resolved.index("(square)"), len(resolved)
            assert json.loads(text) == {
                "source": resolved,
                "tokens": [["group", i, i+1], ["verb", i+1, i+7],
                           ["group", i+7, i+8], ["adverb", i+9, end]],
                "groups": [["derived-verb", i, end]],
            }, text
    else:
        assert text == VALUES.get(sentence, ""), (sentence, text)


def exercise(proc, source, modules):
    def send(sentence):
        inspecting = sentence.startswith(":explain ")
        before = pickle.dumps(modules)
        out = StringIO()
        try:
            with redirect_stdout(out):
                prompt["submit"](None if inspecting else proc, sentence, modules, modules.main)
        except ValueError as error:
            assert sentence in FAILURES and FAILURES[sentence] in str(error), (sentence, error)
            print(sentence, "ERROR", str(error)[:260])
            return None
        finally:
            if inspecting:
                assert pickle.dumps(modules) == before
        text = out.getvalue().strip()
        check_response(sentence, text)
        if text:
            print(sentence, "=>", text)
        return text

    for line in [
        "f is double", "rate is square", "speed is rate derivative", "alias is speed",
        "modifier slope f is f derivative", "tangent is rate slope",
        ":explain --definition speed", ":explain --definition alias",
        ":explain --definition tangent", ":explain speed", ":explain tangent",
        "speed 3", "tangent 3", "rate is double", "f is 9", "alias 3", "rate derivative 3",
        "tangent 3", "rate slope 3", "rate is 11", "rate", "speed 3", "tangent 3",
        ":explain rate derivative", ":explain --definition slope", ":explain unsure",
        ":explain --definition unsure", "speed is floor derivative", "speed 3",
        ":explain speed", ":explain --definition speed", "import woods",
        ":explain --definition woods.frozen", ":explain woods.frozen", "woods.frozen 3",
        "woods.rate woods.slope 3", "rate", "f", "alias 3", ":explain alias",
    ]:
        send(line)
    return 0


(root / "woods.mojj").write_text("""f is double
modifier slope f is f derivative
rate is square
frozen is rate slope
rate is double
""")
if not __debug__:
    raise SystemExit("Enable Python assertions")
sys.exit(prompt["run"](None, root, driver=exercise))
