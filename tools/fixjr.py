"""fixjr.py - build, and where a jr can't reach, make it a jp (repeats)."""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
for _ in range(50):
    r = subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'build.py')], capture_output=True, text=True)
    m = re.search(r'build failed: (\S+?):(\d+): jr out of range', r.stdout + r.stderr)
    if not m:
        print((r.stdout + r.stderr)[-400:])
        break
    fname, line = m.group(1), int(m.group(2))
    path = [os.path.join(dp, fname) for dp, _, fs in os.walk(os.path.join(ROOT, 'src')) if fname in fs][0]
    lines = open(path).read().split('\n')
    lines[line - 1] = lines[line - 1].replace('jr ', 'jp ', 1)
    open(path, 'w').write('\n'.join(lines))
    print('jp at', fname, line)
