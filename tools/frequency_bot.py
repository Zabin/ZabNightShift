"""frequency_bot.py - a Frequency Plan player that reads the grid off the screen.

It reads each cell's tiles from the map (the channel drawn there) and the
EVEN BAND shading from the cell palettes, works the answer out with the
logic solver in channels.py, then sets the pen to each channel in turn and
places it, the way a person fills one channel at a time. A careless player
sometimes puts a wrong channel down, sees it turn red, and takes it back.
"""
import random

import channels
import survey_bot

GX, GY = 1, 3


def read_screen(g):
    """(grid, even) as the screen shows them; even is None outside EVEN BAND."""
    d = survey_bot.defs()
    base, attr = g.SYMS['wMapT'], g.SYMS['wMapA']
    grid = [[0] * 6 for _ in range(6)]
    shade = [[None] * 6 for _ in range(6)]
    for r in range(6):
        for c in range(6):
            pos = (GY + 2 * r) * 32 + GX + 2 * c
            t = g.m[base + pos]
            k = t - d['FQ_T_DIG']
            grid[r][c] = k // 16 if 0 <= k < 7 * 16 else 0
            pal = g.m[attr + pos] & 7
            shade[r][c] = pal in (5, 6)
    if not g['wFqEven']:
        return grid, None
    even = [[shade[r][c] if not grid[r][c] else grid[r][c] % 2 == 0 for c in range(6)] for r in range(6)]
    return grid, even


def set_pen(g, v, think=2):
    for _ in range(8):
        if g['wFqPen'] == v:
            return
        g.press('select', 2, 2)
        g.tick(think)


def goto(g, r, c, think=2):
    for axis, want, plus, minus in (('wFqCX', c, 'right', 'left'), ('wFqCY', r, 'down', 'up')):
        for _ in range(8):
            cur = g[axis]
            if cur == want:
                break
            fwd = (want - cur) % 6
            g.press(plus if fwd <= 3 else minus, 2, 1)
            g.tick(think)


def solve(g, think=2, careless=0.0, rng=None, limit=60 * 60 * 20):
    """Fill the open plan. Returns frames used, or None if the screen's grid
    has no logical answer (or the plan never reads as filed)."""
    rng = rng or random.Random(1)
    start = g.frames
    grid, even = read_screen(g)
    sol, lv = channels.logic(grid, even, 2)
    if sol is None:
        return None
    for v in range(1, 7):
        cells = [(r, c) for r in range(6) for c in range(6) if sol[r][c] == v and not grid[r][c]]
        if not cells:
            continue
        set_pen(g, v, think)
        for r, c in cells:
            if g['wFqDone'] or g.frames - start > limit:
                break
            if careless and rng.random() < careless:
                # a wrong cell first: one that is empty and not this channel's
                wrong = [(a, b) for a in range(6) for b in range(6)
                         if not g.at('wFqCell', a * 6 + b) and sol[a][b] != v]
                if wrong:
                    a, b = rng.choice(wrong)
                    goto(g, a, b, think)
                    g.press('a', 2, 2)
                    g.tick(rng.randint(20, 60))
                    g.press('a', 2, 2)          # again: take it back
            goto(g, r, c, think)
            if g.at('wFqCell', r * 6 + c) != v:
                g.press('a', 2, 2)
            g.tick(think)
    g.tick(10)
    return g.frames - start if g['wFqDone'] else None
