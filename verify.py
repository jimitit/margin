"""Launch the real bundle executable with offline fixtures only."""
from pathlib import Path
import subprocess as sp,sys,time,select
app=Path("dist/Margin.app")
binary=app/"Contents/MacOS/Margin"
folder=Path(".dispatch-screenshots")/sys.argv[1]
folder.mkdir(parents=True,exist_ok=True)
done=folder/"exit"
if done.exists():done.unlink()
print("bytes bundle",sum(x.stat().st_size for x in app.rglob("*") if x.is_file()),"executable",binary.stat().st_size,flush=True)
t=time.monotonic()
p=sp.Popen([binary,"--mock-api","--verify",folder.absolute()],stdout=sp.PIPE)
try:
    for expected in [b'ready',b'UI checks passed']:
        assert select.select([p.stdout],[],[],30)[0]
        line=p.stdout.readline().strip()
        print(line,time.monotonic()-t,flush=True)
        assert line==expected,p.poll()
    time.sleep(2)
    sp.run(['ps','-p',str(p.pid),'-o','rss,%cpu'],timeout=4)
    try:
        a=sp.run(['leaks',str(p.pid)],stdout=sp.PIPE,stderr=sp.STDOUT,timeout=18)
        Path(".proof/leaks"+sys.argv[1]).write_bytes(a.stdout)
        print('\n'.join(x for x in a.stdout.decode(errors='replace').splitlines() if 'leaked' in x or 'Error' in x or 'denied' in x)[:600],a.returncode)
    except sp.TimeoutExpired:print('leaks timeout')
    done.touch()
    assert p.wait(timeout=6)==0
finally:
    if p.poll() is None:p.terminate();p.wait(timeout=4)
    if done.exists():done.unlink()
