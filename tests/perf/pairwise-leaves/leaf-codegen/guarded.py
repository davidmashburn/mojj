"""Guard children as process groups, preserving full logs on failure/stop."""
import datetime as dt, json, os, signal, subprocess, time
from pathlib import Path

class Guard:
    def __init__(self, stop_root, deadline, budget, output, env=None):
        if not __debug__:raise ValueError('Python assertion checks must remain enabled')
        self.stop_root=Path(stop_root); self.deadline=dt.datetime.fromisoformat(deadline.replace('Z','+00:00'))
        if self.deadline.tzinfo is None: raise ValueError('UTC offset required')
        self.limit=time.monotonic()+budget; self.output=Path(output); self.env=env
        self.check(); self.output.mkdir(exist_ok=True,parents=True)
    def check(self):
        if any((self.stop_root/n).exists() for n in ['event.json','closed']) or dt.datetime.now(dt.timezone.utc)>=self.deadline or time.monotonic()>=self.limit:
            raise RuntimeError('STOP marker/deadline/budget')
    def run(self, argv, label, cwd, seconds=60):
        self.check(); start=time.monotonic(); error=None
        with (self.output/(label+'.stdout')).open('w') as out, (self.output/(label+'.stderr')).open('w') as err:
            child=subprocess.Popen(list(map(str,argv)),cwd=cwd,env=self.env,stdout=out,stderr=err,start_new_session=True)
            try:
                while child.poll() is None:
                    self.check()
                    if time.monotonic()-start>=seconds:raise RuntimeError('child budget: '+label)
                    time.sleep(.05)
                self.check()
            except BaseException as e:
                error=str(e)
                try:os.killpg(child.pid,signal.SIGTERM)
                except ProcessLookupError:pass
                try:child.wait(timeout=.3)
                except subprocess.TimeoutExpired:
                    os.killpg(child.pid,signal.SIGKILL);child.wait()
            finally:
                with (self.output/'commands.jsonl').open('a') as f:
                    f.write(json.dumps({'utc':dt.datetime.now(dt.timezone.utc).isoformat(),'argv':list(map(str,argv)),'exit':child.returncode,'error':error,'seconds':time.monotonic()-start})+'\n')
        if error:raise RuntimeError(error)
        if child.returncode:raise RuntimeError(f'{label}: exit {child.returncode}; logs {self.output}')
        return self.output/(label+'.stdout')
