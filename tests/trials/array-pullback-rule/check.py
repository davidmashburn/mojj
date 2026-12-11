"""Run only this trial; retain bounded logs and source fingerprints locally."""

import hashlib
import json
import platform
import shutil
import subprocess
from datetime import datetime, timezone
from pathlib import Path


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
EVIDENCE = HERE / "evidence"


def main():
    mojo = shutil.which("mojo")
    if not mojo:
        raise SystemExit("Run with: pixi run python3 tests/trials/array-pullback-rule/check.py")
    EVIDENCE.mkdir(exist_ok=True)
    version = subprocess.check_output([mojo, "--version"], text=True).strip()
    result = {
        "captured_at_utc": datetime.now(timezone.utc).isoformat(),
        "base_revision": subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True
        ).strip(),
        "platform": platform.platform(),
        "toolchain": version,
        "source_sha256": {
            name: hashlib.sha256((HERE / name).read_bytes()).hexdigest()
            for name in ["rules.mojo", "trial.mojo", "unsupported.mojo", "check.py"]
        },
        "checks": [],
    }
    for name, source, flags, expected_diagnostic in [
        ("contract-off", "trial.mojo", ["--fp-mode", "contract=off"], None),
        ("default-mode", "trial.mojo", [], None),
        ("unsupported", "unsupported.mojo", [], "no array gradient rule for monad"),
    ]:
        command = ["mojo", "run", *flags, "-I", "src", str((HERE / source).relative_to(ROOT))]
        log = EVIDENCE / (name + ".log")
        completed = subprocess.run(
            command, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, timeout=180,
        )
        text = completed.stdout.replace(mojo, "mojo").replace(str(ROOT) + "/", "")
        log.write_text(text)
        passed = (
            completed.returncode != 0 and expected_diagnostic in text
            if expected_diagnostic
            else completed.returncode == 0 and "array pullback rule trial: PASS" in text
        )
        result["checks"].append({
            "name": name,
            "command": command,
            "returncode": completed.returncode,
            "expected_diagnostic": expected_diagnostic,
            "passed": passed,
            "log": log.name,
        })
        print(f"{name}: {'PASS' if passed else 'FAIL'} ({log.relative_to(ROOT)})", flush=True)
    (EVIDENCE / "results.json").write_text(json.dumps(result, indent=2) + "\n")
    if not all(check["passed"] for check in result["checks"]):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
