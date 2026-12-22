"""fleet.py - the skies of Fleet Plot.

A sky is a square grid holding a constellation of satellites: straight runs
of 1 to 4 cells, across or down, that never touch, not even at a corner.
The player sees how many satellite cells each row and column holds and a few
revealed cells, and must find the whole constellation.

A revealed cell shows what is there: open sky, a single satellite, an end
(which way the rest lies) or a middle piece. Hints are added until the sky
has exactly one answer, then thinned out again while it stays unique.

    python3 tools/fleet.py            # check the saved skies
    python3 tools/fleet.py --make     # make them again
"""
import json
import os
import random

DATA = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'data', 'fleet.json')
FLEETS = {8: [3, 2, 2, 1, 1, 1], 10: [4, 3, 3, 2, 2, 2, 1, 1, 1, 1]}
PACKS = [('LOW ORBIT', 8, 'easy', 12), ('HIGH ORBIT', 10, 'easy', 12), ('DEEP SPACE', 10, 'hard', 12)]

# hint kinds: 0 sky, 1 single, 2 end with the rest to the right, 3 end down,
# 4 end left, 5 end up, 6 middle
SKY, SINGLE, MID = 0, 1, 6


def place_fleet(n, fleet, rng):
    while True:
        grid = [[0] * n for _ in range(n)]
        ok = True
        for size in fleet:
            spots = []
            for horiz in (True, False):
                for r in range(n):
                    for c in range(n):
                        cells = [(r, c + k) if horiz else (r + k, c) for k in range(size)]
                        if all(0 <= y < n and 0 <= x < n for y, x in cells) and all(
                                grid[y + dy][x + dx] == 0
                                for y, x in cells for dy in (-1, 0, 1) for dx in (-1, 0, 1)
                                if 0 <= y + dy < n and 0 <= x + dx < n):
                            spots.append(cells)
            if not spots:
                ok = False
                break
            for y, x in rng.choice(spots):
                grid[y][x] = 1
        if ok:
            return grid


def counts(grid):
    n = len(grid)
    return [sum(r) for r in grid], [sum(grid[r][c] for r in range(n)) for c in range(n)]


def kind_at(grid, r, c):
    n = len(grid)
    if not grid[r][c]:
        return SKY

    def on(y, x):
        return 0 <= y < n and 0 <= x < n and grid[y][x]
    right, down, left, up = on(r, c + 1), on(r + 1, c), on(r, c - 1), on(r - 1, c)
    k = right + down + left + up
    if k == 0:
        return SINGLE
    if k == 2:
        return MID
    return 2 if right else 3 if down else 4 if left else 5


def solve(n, fleet, rows, cols, hints, limit=2):
    """All answers (up to limit) for the counts and hints {(r, c): kind}."""
    grid = [[-1] * n for _ in range(n)]      # -1 unknown, 0 sky, 1 satellite
    for (r, c), k in hints.items():
        grid[r][c] = 0 if k == SKY else 1
    out = []
    order = sorted(fleet, reverse=True)
    rowleft, colleft = rows[:], cols[:]
    occ = [[0] * n for _ in range(n)]       # placed satellite cells
    block = [[0] * n for _ in range(n)]     # cells next to a placed satellite

    def fits(cells):
        for y, x in cells:
            if grid[y][x] == 0 or occ[y][x] or block[y][x]:
                return False
        rc = {}
        cc = {}
        for y, x in cells:
            rc[y] = rc.get(y, 0) + 1
            cc[x] = cc.get(x, 0) + 1
        return all(rowleft[y] >= k for y, k in rc.items()) and all(colleft[x] >= k for x, k in cc.items())

    def put(cells, d):
        for y, x in cells:
            occ[y][x] += d
            rowleft[y] -= d
            colleft[x] -= d
        for y, x in cells:
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    if 0 <= y + dy < n and 0 <= x + dx < n:
                        block[y + dy][x + dx] += d

    def check_hints():
        for (r, c), k in hints.items():
            if k != SKY and not occ[r][c]:
                return False
            if k != SKY and kind_at(occ, r, c) != k:
                return False
        return True

    sat_hints = [(r, c) for (r, c), k in hints.items() if k != SKY]

    def shape_ok(cells):
        """A ship over a hinted cell must show that hint's shape there."""
        if not any((y, x) in hints for y, x in cells):
            return True
        tmp = [[0] * n for _ in range(n)]
        for y, x in cells:
            tmp[y][x] = 1
        return all(kind_at(tmp, y, x) == hints[(y, x)] for y, x in cells if (y, x) in hints)

    def alive():
        """Every hinted satellite cell can still be covered; every row and
        column can still reach its count."""
        for y, x in sat_hints:
            if not occ[y][x] and block[y][x]:
                return False
        for y in range(n):
            if rowleft[y] and rowleft[y] > sum(1 for x in range(n) if grid[y][x] != 0 and not occ[y][x]
                                                 and not block[y][x]):
                return False
        for x in range(n):
            if colleft[x] and colleft[x] > sum(1 for y in range(n) if grid[y][x] != 0 and not occ[y][x]
                                                 and not block[y][x]):
                return False
        return True

    def rec(i, start):
        if len(out) >= limit:
            return
        if i == len(order):
            if not any(rowleft) and not any(colleft) and check_hints():
                out.append([row[:] for row in occ])
            return
        size = order[i]
        # same-size ships in a fixed order (no repeats)
        spots = []
        for horiz in ((True, False) if size > 1 else (True,)):
            for r in range(n):
                for c in range(n):
                    cells = [(r, c + k) if horiz else (r + k, c) for k in range(size)]
                    if all(0 <= y < n and 0 <= x < n for y, x in cells):
                        spots.append(cells)
        for idx in range(start if i and order[i - 1] == size else 0, len(spots)):
            cells = spots[idx]
            if fits(cells) and shape_ok(cells):
                put(cells, 1)
                if alive():
                    rec(i + 1, idx + 1)
                put(cells, -1)
                if len(out) >= limit:
                    return

    rec(0, 0)
    return out


def make(rng, n, level):
    fleet = FLEETS[n]
    while True:
        grid = place_fleet(n, fleet, rng)
        rows, cols = counts(grid)
        if max(rows + cols) > 9:
            continue
        cells = [(r, c) for r in range(n) for c in range(n)]
        rng.shuffle(cells)
        hints = {}
        # add hints, satellites first, until there is one answer
        sats = [p for p in cells if grid[p[0]][p[1]]]
        sky = [p for p in cells if not grid[p[0]][p[1]]]
        pool = sats[:3] + sky[:6] + sats[3:] + sky[6:]
        for p in pool:
            if len(solve(n, fleet, rows, cols, hints)) == 1:
                break
            hints[p] = kind_at(grid, *p)
        if len(solve(n, fleet, rows, cols, hints)) != 1:
            continue
        # thin them out while it stays unique
        for p in list(hints):
            k = hints.pop(p)
            if len(solve(n, fleet, rows, cols, hints)) != 1:
                hints[p] = k
        if level == 'easy':          # easy skies get three more hints than they need
            extra = [p for p in cells if p not in hints][:3]
            for p in extra:
                hints[p] = kind_at(grid, *p)
        return grid, rows, cols, hints


def packs(seed=11):
    rng = random.Random(seed)
    out = []
    for name, n, level, count in PACKS:
        out.append({'name': name, 'size': n, 'skies': []})
        for _ in range(count):
            grid, rows, cols, hints = make(rng, n, level)
            out[-1]['skies'].append({'grid': grid, 'rows': rows, 'cols': cols,
                                     'hints': [[r, c, k] for (r, c), k in sorted(hints.items())]})
    return out


def load():
    return json.load(open(DATA))


def check_all():
    bad = total = 0
    for p in load():
        n = p['size']
        for s in p['skies']:
            total += 1
            hints = {(r, c): k for r, c, k in s['hints']}
            got = solve(n, FLEETS[n], s['rows'], s['cols'], hints)
            if len(got) != 1 or got[0] != s['grid']:
                bad += 1
    return total, bad


if __name__ == '__main__':
    import sys
    import time
    t = time.time()
    if '--make' in sys.argv:
        json.dump(packs(), open(DATA, 'w'))
    for p in load():
        hs = [len(s['hints']) for s in p['skies']]
        print(p['name'], p['size'], len(p['skies']), 'hints', min(hs), '-', max(hs))
    total, bad = check_all()
    print(f'{total} skies, {bad} bad ({time.time() - t:.1f}s)')
