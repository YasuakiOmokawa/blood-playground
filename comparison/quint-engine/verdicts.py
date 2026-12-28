import os
import re
import subprocess
import time

here = os.path.dirname(os.path.abspath(__file__))
quint = os.environ.get('QUINT', 'quint')
names = ['as written', 'DropTeamLock', 'DropRecount', 'DropTeamLock + LockAdminRows']
most_halfway = 3

started = time.time()
for version, name in enumerate(names):
    for halfway in range(most_halfway + 1):
        began = time.time()
        finished = subprocess.run([quint, 'verify', 'runs.qnt', f'--main=v{version}h{halfway}', '--backend', 'veil'], capture_output=True, text=True, cwd=here)
        out = finished.stdout + finished.stderr
        explored = re.search(r'Explored (\d+) states', out)
        if re.search(r'^\[violation\]', out, re.M):
            steps = len(re.findall(r'^\[State \d+\]', out, re.M)) - 1
            broken = ', '.join(re.findall(r'❌ (\w+)', out))
            print(f'{name}\thalfway={halfway}\tbreaks in {steps} steps ({broken})\t{time.time() - began:.1f}s', flush=True)
            break
        if re.search(r'^\[ok\] No violation', out, re.M):
            print(f'{name}\thalfway={halfway}\tholds ({explored.group(1) if explored else "?"} states)\t{time.time() - began:.1f}s', flush=True)
        else:
            print(f'{name}\thalfway={halfway}\terror\t{out.strip().splitlines()[-1][:200] if out.strip() else ""}', flush=True)
            break
print(f'total\t{time.time() - started:.1f}s')
