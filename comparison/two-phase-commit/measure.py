import os
import re
import signal
import subprocess
import sys
import tempfile
import time

label, workdir, limit = sys.argv[1], sys.argv[2], float(sys.argv[3])
command = sys.argv[4:]

logs = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'out')
os.makedirs(logs, exist_ok=True)
log = tempfile.NamedTemporaryFile(prefix=f'{label}.', suffix='.log', dir=logs, delete=False, mode='w')


def kind_of(command_line):
    if 'tlc2.TLC' in command_line:
        return 'tlc'
    if 'apalache.jar' in command_line:
        return 'apalache'
    return os.path.basename(command_line.split()[0]).strip('()')


def descendants_of(root):
    listing = subprocess.run(['ps', '-axo', 'pid=,ppid=,rss=,command='], capture_output=True, text=True).stdout
    children = {}
    for line in listing.splitlines():
        fields = line.split(None, 3)
        if len(fields) == 4:
            children.setdefault(fields[1], []).append(fields)
    found, pending = [], [str(root)]
    while pending:
        for child in children.get(pending.pop(), []):
            found.append(child)
            pending.append(child[0])
    return found


started = time.time()
process = subprocess.Popen(['/usr/bin/time', '-l'] + command, cwd=workdir, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
peak = {}
timed_out = False
while process.poll() is None:
    if time.time() - started > limit:
        timed_out = True
        os.killpg(process.pid, signal.SIGTERM)
        time.sleep(2)
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass
        break
    for _, _, rss, command_line in descendants_of(process.pid):
        kind = kind_of(command_line)
        if kind != 'time':
            peak[kind] = max(peak.get(kind, 0), int(rss))
    time.sleep(0.1)
process.wait()

text = open(log.name).read()
states = re.search(r'(\d+) distinct states found, 0 states left|Explored (\d+) states|proved: (\d+) distinct states', text)
real = re.search(r'^\s*([0-9.]+) real', text, re.M)
if timed_out or not real:
    seconds = f'over {int(limit)}'
else:
    seconds = real.group(1)
if re.search(r'^\[violation\]|is violated|^violated:', text, re.M):
    verdict = 'violated'
elif re.search(r'^\[ok\] No violation|No error has been found|^proved:', text, re.M):
    verdict = 'holds'
elif timed_out:
    verdict = 'timeout'
else:
    verdict = 'unknown'
memory = ' '.join(f'{kind}={kilobytes / 1048576:.2f}GB' for kind, kilobytes in sorted(peak.items()))
count = next((group for group in states.groups() if group), '?') if states else '?'
print(f'{label}\tstates={count}\tseconds={seconds}\tpeak[{memory}]\t{verdict}\tlog=out/{os.path.basename(log.name)}', flush=True)
