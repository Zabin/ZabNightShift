"""channels.py - the 6x6 channel grids of Frequency Plan.

Rules: channels 1-6, no channel twice in a row, a column or a 2x3 sector
(2 rows high, 3 columns wide). In the EVEN BAND pack, shaded cells hold an
even channel (2, 4, 6) and the others an odd one.

A logic solver works the way a person does, with levels:
  1  naked singles and hidden singles
  2  also pairs (naked and hidden) and pointing (a channel boxed into one row
     or column of a sector, or a sector of one row or column)
A puzzle ships only when the logic solves it with no guessing, which also
proves it has one answer; count() is a backtracking cross-check.

    python3 tools/channels.py          # check the saved packs
    python3 tools/channels.py --make   # make them again (about 2 minutes)
"""
import random

N = 6
UNITS = []
for r in range(N):
    UNITS.append([(r, c) for c in range(N)])
for c in range(N):
    UNITS.append([(r, c) for r in range(N)])
for br in range(0, N, 2):
    for bc in range(0, N, 3):
        UNITS.append([(br + dr, bc + dc) for dr in range(2) for dc in range(3)])
PEERS = {}
for r in range(N):
    for c in range(N):
        PEERS[(r, c)] = {p for u in UNITS if (r, c) in u for p in u} - {(r, c)}
ALL = frozenset(range(1, 7))


def cands(grid, even=None):
    """Candidate sets for every cell (a given cell has just its value)."""
    out = {}
    for r in range(N):
        for c in range(N):
            v = grid[r][c]
            if v:
                out[(r, c)] = {v}
                continue
            s = set(ALL) - {grid[p[0]][p[1]] for p in PEERS[(r, c)]}
            if even is not None:
                s &= {2, 4, 6} if even[r][c] else {1, 3, 5}
            out[(r, c)] = s
    return out


def logic(grid, even=None, level=2):
    """Solve by logic up to `level`. Returns (solved grid or None, hardest level used)."""
    g = [row[:] for row in grid]
    cs = cands(g, even)
    used = 0
    while True:
        if any(not s for s in cs.values()):
            return None, used
        if all(len(s) == 1 for s in cs.values()):
            return [[next(iter(cs[(r, c)])) for c in range(N)] for r in range(N)], used
        if step1(cs):
            used = max(used, 1)
            continue
        if level >= 2 and step2(cs):
            used = max(used, 2)
            continue
        return None, used


def place(cs, cell, v):
    cs[cell] = {v}
    for p in PEERS[cell]:
        cs[p].discard(v)


def step1(cs):
    for cell, s in cs.items():
        if len(s) == 1:
            v = next(iter(s))
            if any(v in cs[p] for p in PEERS[cell]):
                place(cs, cell, v)
                return True
    for u in UNITS:
        for v in ALL:
            where = [cell for cell in u if v in cs[cell]]
            if len(where) == 1 and len(cs[where[0]]) > 1:
                place(cs, where[0], v)
                return True
    return False


def step2(cs):
    changed = False
    for u in UNITS:
        # naked pairs
        two = [cell for cell in u if len(cs[cell]) == 2]
        for i in range(len(two)):
            for j in range(i + 1, len(two)):
                a, b = two[i], two[j]
                if cs[a] == cs[b]:
                    for cell in u:
                        if cell not in (a, b) and cs[cell] & cs[a]:
                            cs[cell] -= cs[a]
                            changed = True
        # hidden pairs
        for v in ALL:
            for w in ALL:
                if w <= v:
                    continue
                wv = [cell for cell in u if v in cs[cell]]
                ww = [cell for cell in u if w in cs[cell]]
                if len(wv) == 2 and wv == ww:
                    for cell in wv:
                        if cs[cell] != {v, w}:
                            cs[cell] = {v, w}
                            changed = True
        if changed:
            return True
    # pointing and box-line
    for u in UNITS:
        for v in ALL:
            where = [cell for cell in u if v in cs[cell] and len(cs[cell]) > 1]
            if len(where) < 2:
                continue
            for other in UNITS:
                if other is u or not all(cell in other for cell in where):
                    continue
                for cell in other:
                    if cell not in u and v in cs[cell] and len(cs[cell]) > 1:
                        cs[cell].discard(v)
                        changed = True
            if changed:
                return True
    return changed


def count(grid, even=None, limit=2):
    """Number of answers (up to limit), by backtracking."""
    g = [row[:] for row in grid]
    n = 0

    def rec():
        nonlocal n
        cs = cands(g, even)
        empty = [(len(s), cell) for cell, s in cs.items() if not g[cell[0]][cell[1]]]
        if not empty:
            n += 1
            return
        k, (r, c) = min(empty)
        for v in sorted(cs[(r, c)]):
            g[r][c] = v
            rec()
            g[r][c] = 0
            if n >= limit:
                return

    rec()
    return n


def full_grid(rng):
    g = [[0] * N for _ in range(N)]

    def rec(i):
        if i == N * N:
            return True
        r, c = divmod(i, N)
        vals = list(cands(g)[(r, c)])
        rng.shuffle(vals)
        for v in vals:
            g[r][c] = v
            if rec(i + 1):
                return True
        g[r][c] = 0
        return False

    rec(0)
    return g


def make(rng, kind):
    """kind 'easy' (singles only), 'hard' (needs level 2), 'even' (parity shading)."""
    while True:
        sol = full_grid(rng)
        even = [[v % 2 == 0 for v in row] for row in sol] if kind == 'even' else None
        grid = [row[:] for row in sol]
        cells = [(r, c) for r in range(N) for c in range(N)]
        rng.shuffle(cells)
        for r, c in cells:
            keep = grid[r][c]
            grid[r][c] = 0
            got, lv = logic(grid, even, 1 if kind == 'easy' else 2)
            if got is None:
                grid[r][c] = keep
        got, lv = logic(grid, even, 2)
        assert got == sol
        givens = sum(1 for row in grid for v in row if v)
        if kind == 'easy' and lv == 1 and givens <= 16:
            return grid, sol
        if kind == 'hard' and lv == 2 and givens <= 13:
            return grid, sol
        if kind == 'even' and givens <= 9:
            return grid, sol


PACKS = [('DAY ROSTER', 'easy', 16), ('NIGHT ROSTER', 'hard', 16), ('EVEN BAND', 'even', 8)]


def packs(seed=6):
    rng = random.Random(seed)
    out = []
    for name, kind, n in PACKS:
        puz = [make(rng, kind) for _ in range(n)]
        out.append((name, kind, puz))
    return out


DATA = __import__('os').path.join(__import__('os').path.dirname(__import__('os').path.abspath(__file__)),
                                  'data', 'frequency.json')


def load():
    """The packs as made by packs() and saved in tools/data/frequency.json."""
    import json
    return [(p['name'], p['kind'], [(q['grid'], q['solution']) for q in p['puzzles']])
            for p in json.load(open(DATA))]


def check_all():
    bad = 0
    total = 0
    for name, kind, puz in load():
        for grid, sol in puz:
            total += 1
            even = [[v % 2 == 0 for v in row] for row in sol] if kind == 'even' else None
            got, lv = logic(grid, even, 2)
            if got != sol or count(grid, even) != 1:
                bad += 1
    return total, bad


if __name__ == '__main__':
    import time
    import json
    import sys
    t = time.time()
    if '--make' in sys.argv:
        json.dump([{'name': n, 'kind': k, 'puzzles': [{'grid': g, 'solution': s} for g, s in p]}
                   for n, k, p in packs()], open(DATA, 'w'))
    for name, kind, puz in load():
        gv = [sum(1 for row in g for v in row if v) for g, s in puz]
        print(name, kind, len(puz), 'givens', min(gv), '-', max(gv))
    total, bad = check_all()
    print(f'{total} puzzles, {bad} bad ({time.time() - t:.1f}s)')
