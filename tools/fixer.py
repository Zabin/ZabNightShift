"""fixer.py - for a puzzle that line logic can't finish, find small sets of
cell changes that make it fair (greedy, up to 4 changes). A design aid only.

    python3 tools/fixer.py INDEX [INDEX...]     # indexes as nonogram.py prints them
"""
import sys

sys.path.insert(0, __file__.rsplit('/', 1)[0])
import nonogram  # noqa: E402
import puzzles   # noqa: E402


def unknowns(sol):
    rows, cols = nonogram.clues(sol)
    g, _ = nonogram.line_solve(rows, cols)
    return sum(c == -1 for r in g for c in r)


def repair(p, max_flips=4, protect=None):
    sol = [r[:] for r in p.solution]
    flips = []
    for _ in range(max_flips):
        best = None
        for y in range(p.h):
            for x in range(p.w):
                s = [r[:] for r in sol]
                s[y][x] ^= 1
                u = unknowns(s)
                # prefer clearing over filling at the edges of shapes
                key = (u, abs(x - p.w / 2) + abs(y - p.h / 2))
                if best is None or key < best[0]:
                    best = (key, x, y, s)
        sol = best[3]
        flips.append((best[1], best[2]))
        if best[0][0] == 0:
            return flips, sol
    return flips, sol


if __name__ == '__main__':
    for i in map(int, sys.argv[1:]):
        p = puzzles.PUZZLES[i]
        flips, sol = repair(p)
        print(i, p.name, 'flips', flips, 'left', unknowns(sol))
        for y in range(p.h):
            print('   ' + p.rows[y] + '   ' + ''.join(
                ('*' if (x, y) in flips else ('#' if sol[y][x] else '.')) for x in range(p.w)))
