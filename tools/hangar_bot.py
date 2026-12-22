"""hangar_bot.py - a Hangar player that reads the level off the screen.

It reads walls, floor, pads, crates and the loader from the map's tiles (and
a crate's palette, which shows a pad under it), finds the fewest pushes with
a breadth-first search, then walks and pushes. A wandering player takes some
pointless steps and undoes some pushes with B along the way.
"""
import random
from collections import deque

import hangar
import survey_bot

WAYS = {(0, 1): 'right', (1, 0): 'down', (0, -1): 'left', (-1, 0): 'up'}


def read_screen(g):
    d = survey_bot.defs()
    base, attr = g.SYMS['wMapT'], g.SYMS['wMapA']
    w, h = g.at('wHgLevel', 0), g.at('wHgLevel', 1)
    gx, gy = g['wHgGX'], g['wHgGY']
    floor, pads, crates, player = set(), set(), set(), None
    for y in range(h):
        for x in range(w):
            pos = (gy + 2 * y) * 32 + gx + 2 * x
            t, pal = g.m[base + pos], g.m[attr + pos] & 7
            if t in (d['HG_T_FLOOR'], d['HG_T_PAD'], d['HG_T_CRATE'], d['HG_T_LOADER'], d['HG_T_LOADPAD']):
                floor.add((y, x))
            if t == d['HG_T_PAD'] or t == d['HG_T_LOADPAD'] or (t == d['HG_T_CRATE'] and pal == 3):
                pads.add((y, x))
            if t == d['HG_T_CRATE']:
                crates.add((y, x))
            if t in (d['HG_T_LOADER'], d['HG_T_LOADPAD']):
                player = (y, x)
    return floor, pads, crates, player


def plan(floor, pads, crates, player):
    """The fewest pushes: a list of (crate, way). Cells are numbered and
    crates kept as a bit mask, so the search runs fast."""
    cells = sorted(floor)
    idx = {c: i for i, c in enumerate(cells)}
    nb = [[idx.get((c[0] + dy, c[1] + dx), -1) for dy, dx in hangar.DIRS] for c in cells]
    goal = sum(1 << idx[p] for p in pads)

    def reach(cr, start):
        seen = 1 << start
        stack = [start]
        while stack:
            i = stack.pop()
            for j in nb[i]:
                if j >= 0 and not (cr >> j) & 1 and not (seen >> j) & 1:
                    seen |= 1 << j
                    stack.append(j)
        return seen

    def key(cr, p):
        area = reach(cr, p)
        return cr, (area & -area).bit_length() - 1, area

    cr0 = sum(1 << idx[c] for c in crates)
    k0, rep0, area0 = key(cr0, idx[player])
    prev = {(k0, rep0): None}
    q = deque([(k0, rep0, area0)])
    while q:
        cr, rep, area = q.popleft()
        if cr == goal:
            out = []
            st = (cr, rep)
            while prev[st]:
                st, move = prev[st]
                out.append(move)
            return out[::-1]
        m = cr
        while m:
            c = (m & -m).bit_length() - 1
            m &= m - 1
            for d in range(4):
                to = nb[c][d]
                stand = nb[c][d ^ 2]
                if to >= 0 and stand >= 0 and (area >> stand) & 1 and not (cr >> to) & 1:
                    ncr = cr & ~(1 << c) | (1 << to)
                    nk, nrep, narea = key(ncr, c)
                    if (nk, nrep) not in prev:
                        prev[(nk, nrep)] = ((cr, rep), (cells[c], hangar.DIRS[d]))
                        q.append((nk, nrep, narea))
    return None


def plan_slow(floor, pads, crates, player):
    """The fewest pushes: a list of (crate, way)."""
    pads = frozenset(pads)
    start = hangar.norm(floor, frozenset(crates), player)
    prev = {start: None}
    q = deque([start])
    while q:
        st = q.popleft()
        cr, rep = st
        if cr == pads:
            out = []
            while prev[st]:
                st, move = prev[st]
                out.append(move)
            return out[::-1]
        area = hangar.reach(floor, cr, rep)
        for c in cr:
            for dy, dx in hangar.DIRS:
                stand = (c[0] - dy, c[1] - dx)
                to = (c[0] + dy, c[1] + dx)
                if stand in area and to in floor and to not in cr:
                    ns = hangar.norm(floor, (cr - {c}) | {to}, c)
                    if ns not in prev:
                        prev[ns] = (st, (c, (dy, dx)))
                        q.append(ns)
    return None


def path(floor, crates, a, b):
    """Steps (ways) to walk from a to b around the crates."""
    prev = {a: None}
    q = deque([a])
    while q:
        p = q.popleft()
        if p == b:
            out = []
            while prev[p]:
                p, way = prev[p]
                out.append(way)
            return out[::-1]
        for dy, dx in hangar.DIRS:
            n = (p[0] + dy, p[1] + dx)
            if n in floor and n not in crates and n not in prev:
                prev[n] = (p, (dy, dx))
                q.append(n)
    return None


def step(g, way, think):
    g.press(WAYS[way], 2, 2)
    g.tick(think)


def solve(g, think=2, wander=0.0, rng=None):
    """Clear the open level. Returns (pushes, moves) as the game counts them,
    or None if it could not."""
    rng = rng or random.Random(1)
    pushes = []
    for _ in range(400):
        if g['wHgDone']:
            break
        if wander and pushes and rng.random() < wander:
            # a step somewhere (it may push a crate), taken back with B; a
            # step into a wall moves nothing, and then B takes back the step
            # before it: the plan is made again from the screen each time
            w = rng.choice(list(WAYS))
            step(g, w, think)
            if g['wHgDone']:
                break
            g.press('b', 2, 2)
            g.tick(think)
            pushes = []
        floor, pads, crates, player = read_screen(g)
        if not pushes:
            pushes = plan(floor, pads, crates, player)
            if not pushes:
                return None
        c, way = pushes.pop(0)
        walk = path(floor, crates, player, (c[0] - way[0], c[1] - way[1]))
        if walk is None:
            return None
        for w in walk:
            step(g, w, think)
        step(g, way, think)
    g.tick(10)
    if not g['wHgDone']:
        return None
    return g.word('wHgPushes'), g.word('wHgMoves')
