"""fleet_bot.py - a Fleet Plot player that reads the sky off the screen.

It reads the row and column counts and the revealed pieces from the map,
works out the constellation with the solver in fleet.py, then marks it:
satellites with A (painting along each ship, as a person drags), and, if it
is a tidy player, open sky with B along the rows it has finished.
"""
import random

import fleet
import survey_bot

GX, GY = 1, 4


def read_screen(g):
    d = survey_bot.defs()
    base = g.SYMS['wMapT']
    n = g['wFlN']
    rows = [g.m[base + (GY + r) * 32 + GX + n] - (ord('0') - 32) for r in range(n)]
    cols = [g.m[base + (GY - 1) * 32 + GX + c] - (ord('0') - 32) for c in range(n)]
    hints = {}
    for r in range(n):
        for c in range(n):
            t = g.m[base + (GY + r) * 32 + GX + c] - d['FL_T_HINT']
            if 0 <= t <= 6 and g.at('wFlMark', (r + 1) * 12 + c + 1) & 0x80:
                hints[(r, c)] = t
    return n, rows, cols, hints


def goto(g, r, c, think=2):
    n = g['wFlN']
    for axis, want, plus, minus in (('wFlCX', c, 'right', 'left'), ('wFlCY', r, 'down', 'up')):
        for _ in range(12):
            cur = g[axis]
            if cur == want:
                break
            fwd = (want - cur) % n
            g.press(plus if fwd <= n - fwd else minus, 2, 1)
            g.tick(think)


def mark(g, r, c):
    return g.at('wFlMark', (r + 1) * 12 + c + 1)


def solve(g, think=2, tidy=False, careless=0.0, rng=None, limit=60 * 60 * 20):
    rng = rng or random.Random(1)
    start = g.frames
    n, rows, cols, hints = read_screen(g)
    got = fleet.solve(n, fleet.FLEETS[n], rows, cols, hints)
    if len(got) != 1:
        return None
    sol = got[0]
    for r in range(n):
        for c in range(n):
            if g['wFlDone'] or g.frames - start > limit:
                break
            want = sol[r][c]
            m = mark(g, r, c)
            if m & 0x80:
                continue
            if careless and want and rng.random() < careless:
                # a wrong mark beside it first, then taken back
                wc = (c + 1) % n
                if not sol[r][wc] and not mark(g, r, wc):
                    goto(g, r, wc, think)
                    g.press('a', 2, 2)
                    g.tick(rng.randint(20, 60))
                    g.press('a', 2, 2)
            if want and m & 3 != 1:
                goto(g, r, c, think)
                g.press('a', 2, 2)
                g.tick(think)
            elif not want and tidy and m & 3 == 0:
                goto(g, r, c, think)
                g.press('b', 2, 2)
                g.tick(think)
    g.tick(10)
    return g.frames - start if g['wFlDone'] else None
