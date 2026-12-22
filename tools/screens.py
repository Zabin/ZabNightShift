#!/usr/bin/env python3
"""Screenshots and the playtest report, refreshed together. Run it after
every game update:

    python3 tools/screens.py                  # bots on every console
    python3 tools/screens.py --explore 15     # and 15 minutes of the explorer

1. The title and both menu pages, at 2x, into docs/screens/.
2. Every playbot session (tools/playbot.py) from a fresh boot: its results go
   to docs/playtest/bots/results.json, its pictures (2x) to docs/screens/.
3. With --explore N: the save-state explorer (tools/explore.py) for N
   minutes; its report goes to docs/playtest/explorer/report.json.
4. tools/report.py writes docs/PLAYTEST.md from both.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import playbot  # noqa: E402

OUT = os.path.join(ROOT, 'docs', 'screens')
PLAY = os.path.join(ROOT, 'docs', 'playtest')


def save2x(src, name):
    from PIL import Image
    im = Image.open(src).convert('RGB')
    im.resize((im.width * 2, im.height * 2), Image.NEAREST).save(os.path.join(OUT, name))


def shell_pictures(tmp):
    run = playbot.Run('screens', tmp)
    p = playbot.Player(run)
    p.wait_state('TITLE', 300)
    p.tick(150)
    p.screen(os.path.join(tmp, 'title.png'))
    p.press('start')
    p.wait_state('MENU', 200)
    p.settle()
    p.tick(30)
    p.screen(os.path.join(tmp, 'menu.png'))
    p.press('right', 2, 6)
    p.tick(30)
    p.screen(os.path.join(tmp, 'menu2.png'))
    run.stop()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--explore', type=float, default=0, help='minutes of the explorer (0: keep the last report)')
    a = ap.parse_args()
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(os.path.join(PLAY, 'bots'), exist_ok=True)
    tmp = tempfile.mkdtemp(prefix='screens-')
    shell_pictures(tmp)
    results = playbot.run_all(tmp)
    json.dump(results, open(os.path.join(PLAY, 'bots', 'results.json'), 'w'), indent=1)
    for f in sorted(os.listdir(tmp)):
        if f.endswith('.png'):
            save2x(os.path.join(tmp, f), f)
    shutil.rmtree(tmp, ignore_errors=True)
    if a.explore:
        ex_out = os.path.join(PLAY, 'explorer')
        shutil.rmtree(ex_out, ignore_errors=True)
        subprocess.run([sys.executable, os.path.join(HERE, 'explore.py'), '--minutes', str(a.explore),
                        '--out', ex_out], check=True)
    subprocess.run([sys.executable, os.path.join(HERE, 'report.py')], check=True)


if __name__ == '__main__':
    main()
