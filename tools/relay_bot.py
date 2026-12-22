"""relay_bot.py - a Relay Net player that reads the towers off the screen.

It reads each tower and its number from the map, works out the links with
the solver in relay.py, then walks the cursor to each tower and, holding A,
presses towards the next tower once per link. A careless player sometimes
adds a link it doesn't need, sees the tower turn red, and cuts it with B.
"""
import random

import relay
import survey_bot

GX, GY = 1, 3


def read_screen(g):
    d = survey_bot.defs()
    base = g.SYMS['wMapT']
    w, h = g['wRnW'], g['wRnH']
    towers = []
    for r in range(h):
        for c in range(w):
            t = g.m[base + (GY + 2 * r) * 32 + GX + 2 * c] - d['RN_T_TOWER']
            if 0 <= t < 32 and t % 4 == 0:
                towers.append((r, c, t // 4 + 1))
    return w, h, towers


def goto(g, r, c, think=2):
    for axis, want, size, plus, minus in (('wRnCX', c, g['wRnW'], 'right', 'left'),
                                          ('wRnCY', r, g['wRnH'], 'down', 'up')):
        for _ in range(12):
            cur = g[axis]
            if cur == want:
                break
            fwd = (want - cur) % size
            g.press(plus if fwd <= size - fwd else minus, 2, 1)
            g.tick(think)


def link(g, d, button='a', think=2):
    g.hold(button)
    g.tick(2)
    g.press(d, 2, 2)
    g.let_go(button)
    g.tick(think)


def solve(g, think=2, careless=0.0, rng=None, limit=60 * 60 * 20):
    rng = rng or random.Random(1)
    start = g.frames
    w, h, towers = read_screen(g)
    got = relay.solve(w, h, towers)
    if len(got) != 1:
        return None
    edges = relay.edges_of(w, h, towers)
    for k, (a, b, cells) in enumerate(edges):
        if g['wRnDone'] or g.frames - start > limit:
            break
        ra, ca, _ = towers[a]
        rb, cb, _ = towers[b]
        d = 'right' if rb == ra else 'down'
        want = got[0][k]
        if careless and rng.random() < careless and want == 0:
            goto(g, ra, ca, think)
            link(g, d, 'a', think)              # one too many ...
            g.tick(rng.randint(20, 50))
            link(g, d, 'b', think)              # ... cut it again
        if want:
            goto(g, ra, ca, think)
            for _ in range(want):
                link(g, d, 'a', think)
    g.tick(10)
    return g.frames - start if g['wRnDone'] else None
