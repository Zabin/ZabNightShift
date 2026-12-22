#!/usr/bin/env python3
"""Screenshots for the README: the title, both menu pages and every console
that is built, at 2x, into docs/screens/. Run it after every game update.

    python3 tools/screens.py

It plays each console with its bot (tools/playbot.py sessions) and keeps the
pictures those sessions take, plus the title and the menu.
"""
import os
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import playbot  # noqa: E402

OUT = os.path.join(ROOT, 'docs', 'screens')


def save2x(src, name):
    from PIL import Image
    im = Image.open(src).convert('RGB')
    im.resize((im.width * 2, im.height * 2), Image.NEAREST).save(os.path.join(OUT, name))


def main():
    os.makedirs(OUT, exist_ok=True)
    tmp = tempfile.mkdtemp(prefix='screens-')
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
    for name in ('title', 'menu', 'menu2'):
        save2x(os.path.join(tmp, name + '.png'), name + '.png')
    for name, fn in playbot.SESSIONS:
        if name == 'masher':
            continue
        run = playbot.Run(name, tmp)
        p = playbot.Player(run)
        p.to_menu()
        fn(p, {})
        run.stop()
    for f in sorted(os.listdir(tmp)):
        if f.endswith('.png') and f not in ('title.png', 'menu.png', 'menu2.png'):
            save2x(os.path.join(tmp, f), f)
    shutil.rmtree(tmp, ignore_errors=True)
    print('\n'.join(sorted(os.listdir(OUT))))


if __name__ == '__main__':
    main()
