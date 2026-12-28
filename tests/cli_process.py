"""Process helpers for CLI tests that launch a compiler subprocess tree."""
import os
import signal
import subprocess
from contextlib import contextmanager


@contextmanager
def cli_process(args, **kwargs):
    """Keep timeout and assertion failures from leaving compiler children behind."""
    with subprocess.Popen(args, start_new_session=True, **kwargs) as process:
        try:
            yield process
        except BaseException:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            raise


def run_cli(args, *, input=None, check=False, timeout=None, cwd=None):
    """Capture text from a CLI command and clean up its REPL on timeout."""
    with cli_process(
        args, cwd=cwd, text=True, stdin=subprocess.PIPE if input is not None else None,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    ) as process:
        output, errors = process.communicate(input, timeout=timeout)
        result = subprocess.CompletedProcess(process.args, process.returncode, output, errors)
    if check:
        result.check_returncode()
    return result
