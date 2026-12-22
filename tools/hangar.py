"""hangar.py - the levels of Hangar.

Push every spare-parts crate onto a loading pad. The loader walks on the
floor and pushes one crate at a time (it can't pull, and can't push two).

Levels are made by working backwards: a room is carved out, crates are put
on their pads, and a breadth-first search *pulls* crates away from the pads.
The state that needs the most pulls to reach becomes the start, and that
number is the level's par: the fewest pushes that solve it (the search is
exact, so par is a proof as well as a target). solve() checks it forwards.

    python3 tools/hangar.py            # check the saved levels
    python3 tools/hangar.py --make     # make them again
"""
import json
import os
import random
from collections import deque

DATA = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'data', 'hangar.json')
PACKS = [('DAY SHIFT', 2, 10, 8, 6, 12), ('SWING SHIFT', 3, 10, 14, 7, 8), ('GRAVEYARD', 4, 10, 18, 8, 4)]
DIRS = ((0, 1), (1, 0), (0, -1), (-1, 0))       # right, down, left, up


def room(rng, w, h):
    """A floor of connected cells inside a w x h box of walls."""
    while True:
        floor = set()
        for _ in range(rng.randint(3, 5)):
            rw, rh = rng.randint(2, w - 3), rng.randint(2, h - 3)
            x, y = rng.randint(1, w - 1 - rw), rng.randint(1, h - 1 - rh)
            for yy in range(y, y + rh):
                for xx in range(x, x + rw):
                    floor.add((yy, xx))
        # a few pillars inside
        for _ in range(rng.randint(1, 6)):
            p = rng.choice(sorted(floor))
            floor.discard(p)
        if len(floor) < 14:
            continue
        start = next(iter(floor))
        seen = {start}
        q = [start]
        while q:
            y, x = q.pop()
            for dy, dx in DIRS:
                n = (y + dy, x + dx)
                if n in floor and n not in seen:
                    seen.add(n)
                    q.append(n)
        if seen == floor:
            return floor


def reach(floor, crates, start):
    """The floor cells the loader can walk to (crates block)."""
    seen = {start}
    q = [start]
    while q:
        y, x = q.pop()
        for dy, dx in DIRS:
            n = (y + dy, x + dx)
            if n in floor and n not in crates and n not in seen:
                seen.add(n)
                q.append(n)
    return seen


def norm(floor, crates, player):
    return crates, min(reach(floor, crates, player))


def backwards(floor, pads, cap=40000):
    """Pull search from the solved position: {state: pulls} for every state
    (None if there are more than `cap` states: too slow to make)."""
    crates = frozenset(pads)
    dist = {}
    q = deque()
    free = [p for p in floor if p not in crates]
    for p in free:
        st = norm(floor, crates, p)
        if st not in dist:
            dist[st] = 0
            q.append(st)
    while q:
        if len(dist) > cap:
            return None
        st = q.popleft()
        crates, rep = st
        area = reach(floor, crates, rep)
        for c in crates:
            for dy, dx in DIRS:
                # the loader stands at c + d and walks to c + 2d, pulling c to c + d
                stand = (c[0] + dy, c[1] + dx)
                to = (c[0] + 2 * dy, c[1] + 2 * dx)
                if stand in area and to in floor and to not in crates:
                    nc = (crates - {c}) | {stand}
                    ns = norm(floor, nc, to)
                    if ns not in dist:
                        dist[ns] = dist[st] + 1
                        q.append(ns)
    return dist


def solve(floor, pads, crates, player, limit=200000):
    """Fewest pushes from the start (forward search), or None."""
    pads = frozenset(pads)
    start = norm(floor, frozenset(crates), player)
    dist = {start: 0}
    q = deque([start])
    while q:
        st = q.popleft()
        crates, rep = st
        if crates == pads:
            return dist[st]
        if len(dist) > limit:
            return None
        area = reach(floor, crates, rep)
        for c in crates:
            for dy, dx in DIRS:
                stand = (c[0] - dy, c[1] - dx)
                to = (c[0] + dy, c[1] + dx)
                if stand in area and to in floor and to not in crates:
                    nc = (crates - {c}) | {to}
                    ns = norm(floor, nc, c)
                    if ns not in dist:
                        dist[ns] = dist[st] + 1
                        q.append(ns)
    return None


def make(rng, crates_n, w, h, min_par, tries=25):
    """The hardest of `tries` random rooms (by par)."""
    best_lv = None
    for _ in range(tries):
        try:
            lv = make1(rng, crates_n, w, h, min_par)
        except RuntimeError:
            continue
        if best_lv is None or lv['par'] > best_lv['par']:
            best_lv = lv
    return best_lv


def make1(rng, crates_n, w, h, min_par):
    for _ in range(400):
        floor = room(rng, w, h)
        cells = sorted(floor)
        pads = rng.sample(cells, crates_n)
        dist = backwards(floor, pads)
        if dist is None:
            continue
        best = max(dist.values())
        if best < min_par:
            continue
        # among the farthest states, one with no crate on a pad if there is one
        far = [st for st, d in dist.items() if d == best]
        far.sort(key=lambda st: (sum(c in pads for c in st[0]), sorted(st[0])))
        crates, rep = far[0]
        area = sorted(reach(floor, crates, rep))
        player = rng.choice(area)
        return {'w': w, 'h': h, 'floor': [list(p) for p in cells], 'pads': [list(p) for p in pads],
                'crates': [list(c) for c in sorted(crates)], 'player': list(player), 'par': best}
    raise RuntimeError('no level')


def packs(seed=31):
    rng = random.Random(seed)
    out = []
    for name, k, count, min_par, h, tries in PACKS:
        levels = []
        for i in range(count):
            levels.append(make(rng, k, 10, h, min_par, tries))
            print(name, i + 1, 'par', levels[-1]['par'], flush=True)
        levels.sort(key=lambda lv: lv['par'])
        out.append({'name': name, 'levels': levels})
    return out


def load():
    return json.load(open(DATA))


def check_all():
    bad = total = 0
    for p in load():
        for lv in p['levels']:
            total += 1
            floor = {tuple(c) for c in lv['floor']}
            got = solve(floor, [tuple(c) for c in lv['pads']], [tuple(c) for c in lv['crates']],
                        tuple(lv['player']))
            if got != lv['par']:
                bad += 1
    return total, bad


if __name__ == '__main__':
    import sys
    import time
    t = time.time()
    if '--make' in sys.argv:
        json.dump(packs(), open(DATA, 'w'))
    for p in load():
        print(p['name'], len(p['levels']), 'par', [lv['par'] for lv in p['levels']])
    total, bad = check_all()
    print(f'{total} levels, {bad} bad ({time.time() - t:.1f}s)')
