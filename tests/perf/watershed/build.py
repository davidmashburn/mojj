"""Build the Mojj reference, handwritten heap and experimental word programs."""
import json
import subprocess
from pathlib import Path

from walk import lower

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUT = ROOT / "build/watershed"


def block(name, indent):
    statements = []
    for line in (HERE / name).read_text().splitlines():
        target, source = line.split(" =: ")
        statements.append(" " * indent + f"_ = assign_phrase[{json.dumps(source)}](env, {json.dumps(target)})")
    return "\n".join(statements)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    wrapper = (HERE / "phrase.mojo.in").read_text()
    wrapper = wrapper.replace("INITIALIZE_BLOCK", block("initialize.mojj", 4))
    wrapper = wrapper.replace("STEP_BLOCK", block("step.mojj", 8))
    driver = (HERE / "driver.mojo.in").read_text()
    native = (HERE / "trial.mojo").read_text()
    kernels = [("phrase", wrapper, "Int"), ("heap", native, "UInt8")]
    for name in ("watershed", "distance"):
        kernel = lower((HERE / f"{name}.walk").read_text())
        kernels.append((name, kernel, "UInt8"))
    for name in ("watershed", "distance", "high_first"):
        kernels.append((f"policy_{name}", f"from phrase_flood import {name} as flood", "UInt8"))
    for name, kernel, height_type in kernels:
        source = OUT / f"{name}.mojo"
        source.write_text(f"{kernel}\ncomptime Height = {height_type}\n\n{driver}")
        subprocess.run(["pixi", "run", "--locked", "mojo", "build", "-I", "src", "-I", str(HERE), str(source),
                        "-o", str(OUT / name)], cwd=ROOT, check=True)


if __name__ == "__main__":
    main()
