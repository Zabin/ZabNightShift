"""
survey_bot.py - a Sky Survey player that only knows what the screen shows.

It reads the clue numbers from the screen's map (so a wrong clue on screen
shows up as an unsolvable puzzle), works the puzzle out with line logic the
way a person does, one row or column at a time, and moves the cursor and
presses buttons to fill cells and mark X. A careless bot sometimes fills a
wrong cell and fixes it later.

Also Checks: rules every frame must keep (used by tests, bots and the explorer).
"""
import os
import random

import nonogram

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_DEFS = {}


def defs():
    if not _DEFS:
        for line in open(os.path.join(ROOT, 'src', 'gen', 'defs.inc')):
            if line.startswith('DEF '):
                _, k, _, v = line.split()[:4]
                _DEFS[k] = int(v[1:], 16) if v.startswith('$') else int(v)
    return _DEFS


def rec(g, key):
    return g.at('wSvRec', defs()['PZ_' + key])


def read_clues(g):
    """(row clues, column clues) as drawn in the map (empty line = [])."""
    d = defs()
    base = g.SYMS['wMapT']
    W, H, GX, GY = rec(g, 'W'), rec(g, 'H'), rec(g, 'GX'), rec(g, 'GY')
    RPX, CPY = rec(g, 'RPX'), rec(g, 'CPY')
    clue0 = d['SV_T_CLUE']
    rows, cols = [], []
    for y in range(H):
        nums = []
        for x in range(RPX, GX):
            t = g.m[base + (GY + y) * 32 + x]
            if clue0 <= t <= clue0 + 12:
                nums.append(t - clue0)
        rows.append([n for n in nums if n])
    for x in range(W):
        nums = []
        for y in range(CPY, GY):
            t = g.m[base + y * 32 + GX + x]
            if clue0 <= t <= clue0 + 12:
                nums.append(t - clue0)
        cols.append([n for n in nums if n])
    return rows, cols


class Bot:
    """move_frames: frames a d-pad press is held; think: frames between moves;
    careless: chance a fill goes to the wrong cell first; cross: marks X where
    it knows a cell is empty (some people don't bother)."""

    def __init__(self, move_frames=2, think=(2, 4), careless=0.0, cross=True, seed=1):
        self.move_frames = move_frames
        self.think = think
        self.careless = careless
        self.cross = cross
        self.rng = random.Random(seed)
        self.presses = 0
        self.mistakes = 0

    def wait(self, g):
        g.tick(self.rng.randint(*self.think))

    def goto(self, g, x, y):
        W, H = rec(g, 'W'), rec(g, 'H')
        for axis, want, size, plus, minus in (('wSvCX', x, W, 'right', 'left'), ('wSvCY', y, H, 'down', 'up')):
            for _ in range(40):
                cur = g[axis]
                if cur == want or g['wSvDone']:
                    break
                fwd = (want - cur) % size
                b = plus if fwd <= size - fwd else minus
                g.press(b, self.move_frames, 1)
                self.presses += 1
                self.wait(g)

    def tap(self, g, b):
        g.press(b, 2, 2)
        self.presses += 1
        self.wait(g)


def solve(g, bot, limit_frames=60 * 60 * 30):
    """Solve the open puzzle; returns frames used (None if it gave up)."""
    start = g.frames
    rows, cols = read_clues(g)
    W, H = len(cols), len(rows)
    order = [('r', i) for i in range(H)] + [('c', i) for i in range(W)]
    empties = set()             # cells it knows are empty but does not mark (cross=False)
    while not g['wSvDone'] and g.frames - start < limit_frames:
        cells = g.bytes('wSvCell', W * H)
        know = [[0 if (x, y) in empties else {1: 1, 2: 0}.get(cells[y * W + x], -1)
                 for x in range(W)] for y in range(H)]
        progress = False
        for kind, i in order:
            line = know[i] if kind == 'r' else [know[y][i] for y in range(H)]
            new = nonogram.solve_line(rows[i] if kind == 'r' else cols[i], line)
            if new is None:
                return None
            for j, v in enumerate(new):
                if v == line[j] or v == -1:
                    continue
                x, y = (j, i) if kind == 'r' else (i, j)
                if v == 0 and not bot.cross:
                    know[y][x] = 0
                    empties.add((x, y))
                    progress = True
                    continue
                if v == 1 and bot.careless and bot.rng.random() < bot.careless:
                    # fill a wrong cell nearby first, notice, undo it
                    wrong = [(a, b) for b in range(H) for a in range(W)
                             if know[b][a] == -1 and (a, b) != (x, y)]
                    if wrong:
                        a, b = bot.rng.choice(wrong)
                        bot.goto(g, a, b)
                        if g['wSvDone']:
                            return g.frames - start
                        if g.bytes('wSvCell', W * H)[b * W + a] == 0:
                            bot.tap(g, 'a')
                            bot.mistakes += 1
                            g.tick(bot.rng.randint(20, 90))
                            if g['wSvDone']:
                                return g.frames - start
                            bot.tap(g, 'a')
                bot.goto(g, x, y)
                if g['wSvDone']:
                    return g.frames - start
                cur = g.bytes('wSvCell', W * H)[y * W + x]
                if v == 1 and cur != 1:
                    if cur == 2:
                        bot.tap(g, 'b')
                    bot.tap(g, 'a')
                elif v == 0 and cur == 0:
                    bot.tap(g, 'b')
                know[y][x] = v
                progress = True
                if g['wSvDone']:
                    return g.frames - start
        if not progress:
            # nothing left to deduce and not solved: the screen is wrong
            if all(c != -1 for r in know for c in r):
                g.tick(10)
                if g['wSvDone']:
                    break
            return None
    return g.frames - start if g['wSvDone'] else None


class Checks:
    """Rules every frame must keep; broken ones collect in .broken."""

    def __init__(self, g):
        self.g = g
        self.late = []
        self.broken = []
        g.pb.hook_register(0, g.SYMS['AfterVBlank'], self._after_vblank, None)
        self.last_fb = None
        self.frozen = 0
        self.solved = None
        self.best = None
        self.secs = None
        self.puz = None

    def _after_vblank(self, ctx):
        ly = self.g.m[0xFF44]
        if self.g.m[0xFF40] & 0x80 and not (144 <= ly <= 153):
            self.late.append(ly)

    def broke(self, rule, detail=''):
        self.broken.append((self.g.frames, rule, str(detail)))

    def frame(self):
        g = self.g
        if g.frames < 120:
            return
        pc = g.pb.register_file.PC
        if not (pc < 0x8000 or 0xFF80 <= pc <= 0xFFFE):
            self.broke('cpu-left-rom', hex(pc))
        if self.late:
            self.broke('vblank-overrun', self.late[0])
            self.late.clear()
        st = g.state
        if st > 5:
            self.broke('bad-state', st)
        fb = g['wFrame']
        if fb == self.last_fb and g.m[0xFF40] & 0x80:
            self.frozen += 1
            if self.frozen == 120:
                self.broke('main-loop-hung', fb)
        else:
            self.frozen = 0
        self.last_fb = fb
        if g.frames % 15:
            return
        if bytes(g.bytes('wMagic', 4)) != b'NS2!':
            self.broke('save-magic', bytes(g.bytes('wMagic', 4)))
        solved = g.bytes('wSolved', 48)
        best = [g.word('wBest', 2 * i) for i in range(48)]
        if self.solved:
            for i in range(48):
                if self.solved[i] and not solved[i]:
                    self.broke('solved-lost', i)
                if self.solved[i] and best[i] > self.best[i]:
                    self.broke('best-got-worse', (i, self.best[i], best[i]))
        self.solved, self.best = solved, best
        if st == 2 and g['wGameBank'] == g.SYMS.get('SURVEY_BANK', 2) and g['wSvMode'] == 1:
            W, H = rec(g, 'W'), rec(g, 'H')
            if not (g['wSvCX'] < W and g['wSvCY'] < H):
                self.broke('cursor-outside', (g['wSvCX'], g['wSvCY']))
            cells = g.bytes('wSvCell', W * H)
            if any(c > 2 for c in cells):
                self.broke('bad-cell', cells)
            # (the emulator's frame can end half way through the count's
            # update, so it must be wrong at two checks running)
            ok = sum(g.bytes('wSvRowOK', 24))
            if ok != g['wSvOKN']:
                self.okbad = getattr(self, 'okbad', 0) + 1
                if self.okbad >= 2:
                    self.broke('ok-count', (ok, g['wSvOKN']))
            else:
                self.okbad = 0
            puz, secs = g['wSvPuz'], g.word('wSvSecs')
            if puz == self.puz and self.secs is not None and secs < self.secs and g['wSvPause'] == 0:
                if not (secs == 0):
                    self.broke('timer-went-back', (self.secs, secs))
            self.puz, self.secs = puz, secs
            if g['wSvDone'] == 2:
                import puzzles
                p = puzzles.PUZZLES[puz]
                filled = [1 if c == 1 else 0 for c in cells]
                want = [v for r in p.solution for v in r]
                if filled != want:
                    self.broke('solved-but-wrong', p.name)
        else:
            self.puz = self.secs = None
