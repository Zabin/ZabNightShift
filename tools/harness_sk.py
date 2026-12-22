"""
harness.py - runs SprinkleKingdom.gbc headlessly in PyBoy for the tests and bots.

    g = Game()                  # a fresh boot (no save), Game Boy Color
    g.tick(60); g.press('a')
    g['wState']                 # read a variable by its label
"""

import json
import os
import shutil
import tempfile

from pyboy import PyBoy

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROM = os.path.join(ROOT, 'SprinkleKingdom.gbc')
SYMS = json.load(open(os.path.join(ROOT, 'SprinkleKingdom.sym.json')))
TMP = os.environ.get('SK_TMP') or tempfile.mkdtemp(prefix='sprinkle-')

STATE = {'TITLE': 0, 'HUB': 1, 'LOOK': 2, 'BOOK': 3, 'GAME': 4, 'CELEB': 5,
         'FADEOUT': 6, 'FADEIN': 7, 'DMG': 8}
BUTTONS = ['a', 'b', 'start', 'select', 'up', 'down', 'left', 'right']


class Game:
    def __init__(self, keep_save=False, cgb=True, name='game'):
        self.path = os.path.join(TMP, name + '.gbc')
        shutil.copy(ROM, self.path)
        if not keep_save and os.path.exists(self.path + '.ram'):
            os.remove(self.path + '.ram')
        self.pb = PyBoy(self.path, window='null', sound_emulated=False, cgb=cgb)
        self.pb.set_emulation_speed(0)
        self.m = self.pb.memory
        self.frames = 0
        self.held = set()
        self.masks = bytearray()    # buttons held on each frame, for a replay (explore.py)
        self.pokes = []             # RAM set from outside: [frame, address, value]
        self.checks = None          # explore.Checks, when a bot wants every frame checked
        self.broken = None
        self.tick(120)              # the boot ROM takes about 70 frames

    def __getitem__(self, name):
        return self.m[SYMS[name]]

    def __setitem__(self, name, value):
        self.pokes.append([self.frames, SYMS[name], value])
        self.m[SYMS[name]] = value

    @property
    def frame(self):                # the name explore.Checks uses
        return self.frames

    @property
    def pc(self):
        return self.pb.register_file.PC

    def at(self, name, off):
        return self.m[SYMS[name] + off]

    def word(self, name):
        return self.m[SYMS[name]] | self.m[SYMS[name] + 1] << 8

    @property
    def state(self):
        return self['wState']

    def tick(self, n=1):
        mask = 0
        for i, b in enumerate(('a', 'b', 'select', 'start', 'right', 'left', 'up', 'down')):
            if b in self.held:
                mask |= 1 << i
        for _ in range(n):
            self.masks.append(mask)
            self.pb.tick()
            self.frames += 1
            if self.checks and not self.broken:
                self.broken = self.checks.frame()

    def hold(self, b):
        if b not in self.held:
            self.pb.button_press(b)
            self.held.add(b)

    def let_go(self, b=None):
        for k in ([b] if b else list(self.held)):
            if k in self.held:
                self.pb.button_release(k)
                self.held.discard(k)

    def press(self, b, frames=3, after=3):
        self.hold(b)
        self.tick(frames)
        self.let_go(b)
        self.tick(after)

    def wait_state(self, st, limit=600):
        for _ in range(limit):
            if self.state == STATE[st]:
                return True
            self.tick()
        return self.state == STATE[st]

    def to_hub(self):
        """From a fresh boot: title, look picker (first run), carousel."""
        self.wait_state('LOOK', 400) or self.wait_state('HUB', 1)
        if self.state == STATE['LOOK']:
            self.press('a')
        return self.wait_state('HUB', 200)

    def shot(self, path):
        self.pb.screen.image.save(path)

    def stop(self):
        self.let_go()
        self.pb.stop()


def bubble_bot(g, limit=60 * 180, p_right=1.0, rng=None, react=0):
    """Play Bubble Wand until the round ends: walk under the lowest bubble and zap.
    Every `react` frames the bot makes a decision: with chance p_right the
    right one (walk toward the lowest bubble, zap when under it), otherwise a
    random button. It keeps doing it until the next decision."""
    import random
    rng = rng or random.Random(1)
    base = SYMS['wGame']
    start = g.frames
    wrong = None
    t = 0
    while g.state == STATE['GAME'] and g.frames - start < limit:
        if react == 0 or t % react == 0:
            wrong = None if rng.random() < p_right else rng.choice(['left', 'right', 'a', 'up', 'down', None])
        t += 1
        g.let_go()
        if wrong:
            g.hold(wrong)
            if wrong == 'a' and t % 4 == 0:
                g.let_go('a')
            g.tick()
            continue
        px = g.m[base]
        best = None
        for i in range(5):
            if g.m[base + 64 + i] == 1:
                y = g.m[base + 24 + i]
                if best is None or y > best[0]:
                    best = (y, g.m[base + 40 + i])
        if best:
            tx = best[1] - 2
            if tx < px - 3:
                g.hold('left')
            elif tx > px + 3:
                g.hold('right')
            elif t % 6 < 3:
                g.hold('a')
        g.tick()
    g.let_go()
    return g.frames - start
