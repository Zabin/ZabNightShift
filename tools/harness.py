"""
harness.py - runs NightShift.gbc headlessly in PyBoy for the tests and bots.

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
ROM = os.environ.get('NS_ROM') or os.path.join(ROOT, 'NightShift.gbc')   # NS_ROM: test another build
TMP = os.environ.get('NS_TMP') or tempfile.mkdtemp(prefix='nightshift-')

STATE = {'TITLE': 0, 'MENU': 1, 'GAME': 2, 'FADEOUT': 3, 'FADEIN': 4, 'DMG': 5}
BUTTONS = ['a', 'b', 'start', 'select', 'up', 'down', 'left', 'right']


def syms():
    return json.load(open(os.path.splitext(ROM)[0] + '.sym.json'))


class Game:
    def __init__(self, keep_save=False, cgb=True, name='game', rom=None):
        self.SYMS = syms()
        self.path = os.path.join(TMP, name + '.gbc')
        shutil.copy(rom or ROM, self.path)
        if not keep_save and os.path.exists(self.path + '.ram'):
            os.remove(self.path + '.ram')
        self.pb = PyBoy(self.path, window='null', sound_emulated=False, cgb=cgb)
        self.pb.set_emulation_speed(0)
        self.m = self.pb.memory
        self.frames = 0
        self.held = set()
        self.tick(90)

    def __getitem__(self, name):
        return self.m[self.SYMS[name]]

    def __setitem__(self, name, value):
        self.m[self.SYMS[name]] = value

    def at(self, name, off):
        return self.m[self.SYMS[name] + off]

    def set_at(self, name, off, value):
        self.m[self.SYMS[name] + off] = value

    def word(self, name, off=0):
        a = self.SYMS[name] + off
        return self.m[a] | self.m[a + 1] << 8

    def bytes(self, name, n, off=0):
        a = self.SYMS[name] + off
        return [self.m[a + i] for i in range(n)]

    @property
    def state(self):
        return self['wState']

    def tick(self, n=1):
        for _ in range(n):
            self.pb.tick()
            self.frames += 1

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

    def settle(self, limit=120):
        """Wait until no fade is running."""
        for _ in range(limit):
            if self.state not in (STATE['FADEOUT'], STATE['FADEIN']):
                return True
            self.tick()
        return False

    def to_menu(self):
        self.wait_state('TITLE', 300)
        self.tick(10)
        self.press('start')
        return self.wait_state('MENU', 200)

    def open_console(self, n):
        """From the menu: move to console n and open it."""
        self.settle()
        while self['wMenuSel'] != n:
            self.press('down', 2, 4)
        self.press('a')
        self.wait_state('GAME', 200)
        self.settle()

    def shot(self, path):
        self.pb.screen.image.save(path)

    def stop(self):
        self.let_go()
        self.pb.stop()
