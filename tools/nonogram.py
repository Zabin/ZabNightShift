"""
nonogram.py - clues, a line solver and a uniqueness check for Sky Survey.

    python3 tools/nonogram.py          # checks every puzzle in puzzles.py

A puzzle is fair when the line solver finishes it from its clues alone: it
looks at one row or column at a time and only fills or crosses cells that
every arrangement of that line agrees on. Finishing that way also proves the
answer is unique. solve_all() double-checks uniqueness by backtracking.
"""

import sys
from functools import lru_cache

UNKNOWN, EMPTY, FILLED = -1, 0, 1


def runs(cells):
    """The clue of a line of 0/1 cells: lengths of the runs of 1s ([0] when empty)."""
    out, n = [], 0
    for c in cells:
        if c:
            n += 1
        elif n:
            out.append(n)
            n = 0
    if n:
        out.append(n)
    return out or [0]


def clues(sol):
    """(row clues, column clues) of a solution grid (lists of 0/1)."""
    h, w = len(sol), len(sol[0])
    rows = [runs(sol[y]) for y in range(h)]
    cols = [runs([sol[y][x] for y in range(h)]) for x in range(w)]
    return rows, cols


def solve_line(clue, line):
    """Every cell that all arrangements of `clue` consistent with `line` agree on.
    Returns the new line, or None if no arrangement fits."""
    clue = [c for c in clue if c]
    n = len(line)
    line = tuple(line)

    @lru_cache(maxsize=None)
    def fits(i, k):
        """Can clue[k:] be placed in line[i:]?"""
        if k == len(clue):
            return all(line[j] != FILLED for j in range(i, n))
        L = clue[k]
        for s in range(i, n - L + 1):
            # cells i..s-1 empty, s..s+L-1 filled, s+L empty (or end)
            if any(line[j] == FILLED for j in range(i, s)):
                break
            if any(line[j] == EMPTY for j in range(s, s + L)):
                continue
            if s + L < n and line[s + L] == FILLED:
                continue
            if fits(min(s + L + 1, n), k + 1):
                return True
        return False

    if not fits(0, 0):
        return None
    can = [[False, False] for _ in range(n)]

    def mark(i, k):
        # walk every consistent arrangement once per (i, k) state
        if (i, k) in seen:
            return
        seen.add((i, k))
        if k == len(clue):
            for j in range(i, n):
                can[j][0] = True
            return
        L = clue[k]
        for s in range(i, n - L + 1):
            if any(line[j] == FILLED for j in range(i, s)):
                break
            if any(line[j] == EMPTY for j in range(s, s + L)):
                continue
            if s + L < n and line[s + L] == FILLED:
                continue
            nxt = min(s + L + 1, n)
            if fits(nxt, k + 1):
                for j in range(i, s):
                    can[j][0] = True
                for j in range(s, s + L):
                    can[j][1] = True
                if s + L < n:
                    can[s + L][0] = True
                mark(nxt, k + 1)

    seen = set()
    mark(0, 0)
    out = []
    for j in range(n):
        e, f = can[j]
        out.append(UNKNOWN if e and f else (FILLED if f else EMPTY))
    return out


def line_solve(rows, cols, grid=None):
    """Line logic until nothing changes. Returns (grid, passes) where grid may
    still hold UNKNOWN cells; None if a contradiction shows up."""
    h, w = len(rows), len(cols)
    g = grid or [[UNKNOWN] * w for _ in range(h)]
    passes = 0
    dirty_r, dirty_c = set(range(h)), set(range(w))
    while dirty_r or dirty_c:
        passes += 1
        for y in sorted(dirty_r):
            new = solve_line(rows[y], g[y])
            if new is None:
                return None, passes
            for x in range(w):
                if new[x] != g[y][x]:
                    g[y][x] = new[x]
                    dirty_c.add(x)
        dirty_r = set()
        for x in sorted(dirty_c):
            col = [g[y][x] for y in range(h)]
            new = solve_line(cols[x], col)
            if new is None:
                return None, passes
            for y in range(h):
                if new[y] != g[y][x]:
                    g[y][x] = new[y]
                    dirty_r.add(y)
        dirty_c = set()
    return g, passes


def count_solutions(rows, cols, limit=2):
    """Backtracking with line logic: the number of solutions, up to limit."""
    h, w = len(rows), len(cols)

    def rec(g):
        g, _ = line_solve(rows, cols, [r[:] for r in g])
        if g is None:
            return 0
        for y in range(h):
            for x in range(w):
                if g[y][x] == UNKNOWN:
                    total = 0
                    for v in (FILLED, EMPTY):
                        g2 = [r[:] for r in g]
                        g2[y][x] = v
                        total += rec(g2)
                        if total >= limit:
                            return total
                    return total
        return 1
    return rec([[UNKNOWN] * w for _ in range(h)])


def check(sol):
    """(line_solvable, unique, passes, unknown_left) for a 0/1 solution."""
    rows, cols = clues(sol)
    g, passes = line_solve(rows, cols)
    left = sum(c == UNKNOWN for r in g for c in r) if g else -1
    ok = g is not None and left == 0 and all(
        g[y][x] == sol[y][x] for y in range(len(sol)) for x in range(len(sol[0])))
    unique = count_solutions(rows, cols) == 1
    return ok, unique, passes, left


if __name__ == '__main__':
    sys.path.insert(0, __file__.rsplit('/', 1)[0])
    import puzzles
    bad = 0
    for i, p in enumerate(puzzles.PUZZLES):
        ok, unique, passes, left = check(p.solution)
        flag = 'ok ' if ok and unique else 'BAD'
        bad += not (ok and unique)
        print(f'{flag} {i:2} {p.w:2}x{p.h:<2} {p.name:16} passes {passes:2} left {left:3} unique {unique}')
    print(f'{len(puzzles.PUZZLES)} puzzles, {bad} bad')
    sys.exit(1 if bad else 0)
