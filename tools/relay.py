"""relay.py - the networks of Relay Net.

Relay towers stand on a grid, each showing how many links it needs. Links
run straight across or down between two towers, one or two side by side,
never cross another link or pass a tower, and in the end every tower is in
one network. Each puzzle here has exactly one answer, found by solve().

    python3 tools/relay.py            # check the saved networks
    python3 tools/relay.py --make     # make them again
"""
import json
import os
import random

DATA = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'data', 'relay.json')
PACKS = [('LOCAL', 6, 6, 8, 12), ('REGIONAL', 8, 7, 13, 12), ('CONTINENTAL', 9, 7, 17, 12)]


def edges_of(w, h, towers):
    """Every pair of towers that can be linked: (a, b, cells between)."""
    at = {(r, c): i for i, (r, c, n) in enumerate(towers)}
    out = []
    for i, (r, c, n) in enumerate(towers):
        for dr, dc in ((0, 1), (1, 0)):
            cells = []
            y, x = r + dr, c + dc
            while 0 <= y < h and 0 <= x < w and (y, x) not in at:
                cells.append((y, x))
                y, x = y + dr, x + dc
            if (y, x) in at and cells:
                out.append((i, at[(y, x)], cells))
    return out


def solve(w, h, towers, limit=2):
    """Answers (up to limit): lists of link counts per edge of edges_of()."""
    edges = edges_of(w, h, towers)
    need = [n for r, c, n in towers]
    nt = len(towers)
    links = [0] * len(edges)
    used = {}                     # cell -> edge index that runs through it
    out = []
    by_tower = [[] for _ in range(nt)]
    for k, (a, b, cells) in enumerate(edges):
        by_tower[a].append(k)
        by_tower[b].append(k)
    left = need[:]

    def connected():
        seen = {0}
        stack = [0]
        while stack:
            t = stack.pop()
            for k in by_tower[t]:
                if links[k]:
                    a, b, _ = edges[k]
                    o = b if a == t else a
                    if o not in seen:
                        seen.add(o)
                        stack.append(o)
        return len(seen) == nt

    def room(t, k0):
        """Most links tower t can still get from edges >= k0."""
        s = 0
        for k in by_tower[t]:
            if k >= k0:
                a, b, cells = edges[k]
                o = b if a == t else a
                if all(used.get(c, k) == k for c in cells):
                    s += min(2, left[o])
        return s

    def rec(k):
        if len(out) >= limit:
            return
        if k == len(edges):
            if not any(left) and connected():
                out.append(links[:])
            return
        a, b, cells = edges[k]
        # every tower whose last chance this edge is must be able to finish
        free = all(c not in used for c in cells)
        for n in (2, 1, 0) if free else (0,):
            if n > left[a] or n > left[b]:
                continue
            links[k] = n
            left[a] -= n
            left[b] -= n
            if n:
                for c in cells:
                    used[c] = k
            ok = all(left[t] <= room(t, k + 1) for t in (a, b))
            if ok:
                # towers with no edges left must be done
                ok = all(left[t] == 0 or any(kk > k for kk in by_tower[t]) for t in (a, b))
            if ok:
                rec(k + 1)
            if n:
                for c in cells:
                    del used[c]
            left[a] += n
            left[b] += n
            links[k] = 0
            if len(out) >= limit:
                return
    rec(0)
    return out


def generate(w, h, count, rng):
    """A random connected network of `count` towers: (towers, links)."""
    while True:
        grid = {}
        towers = [(rng.randrange(h), rng.randrange(w))]
        grid[towers[0]] = 't'
        links = {}
        tries = 0
        while len(towers) < count and tries < 400:
            tries += 1
            r, c = rng.choice(towers)
            dr, dc = rng.choice(((0, 1), (1, 0), (0, -1), (-1, 0)))
            length = rng.randint(2, max(2, max(w, h) // 2))
            cells = [(r + dr * k, c + dc * k) for k in range(1, length + 1)]
            end = cells[-1]
            if not (0 <= end[0] < h and 0 <= end[1] < w):
                continue
            if any(p in grid for p in cells):
                continue
            # no tower right next to another along the way's sides is fine;
            # keep towers from touching orthogonally to stay readable
            if any(grid.get((end[0] + a, end[1] + b)) == 't' for a, b in ((0, 1), (1, 0), (0, -1), (-1, 0))):
                continue
            for p in cells[:-1]:
                grid[p] = 'h' if dr == 0 else 'v'
            grid[end] = 't'
            towers.append(end)
            links[(towers.index((r, c)), len(towers) - 1)] = rng.choice((1, 1, 2))
        if len(towers) < count:
            continue
        need = [0] * len(towers)
        for (a, b), n in links.items():
            need[a] += n
            need[b] += n
        tw = [(r, c, need[i]) for i, (r, c) in enumerate(towers)]
        return sorted(tw), links


def make(rng, w, h, count):
    while True:
        towers, _ = generate(w, h, count, rng)
        got = solve(w, h, towers)
        if len(got) == 1:
            return towers, got[0]


def packs(seed=21):
    rng = random.Random(seed)
    out = []
    for name, w, h, count, n in PACKS:
        nets = []
        for _ in range(n):
            towers, links = make(rng, w, h, count)
            nets.append({'towers': [list(t) for t in towers], 'links': links})
        out.append({'name': name, 'w': w, 'h': h, 'nets': nets})
    return out


def load():
    return json.load(open(DATA))


def check_all():
    bad = total = 0
    for p in load():
        for net in p['nets']:
            total += 1
            got = solve(p['w'], p['h'], [tuple(t) for t in net['towers']])
            if len(got) != 1 or got[0] != net['links']:
                bad += 1
    return total, bad


if __name__ == '__main__':
    import sys
    import time
    t = time.time()
    if '--make' in sys.argv:
        json.dump(packs(), open(DATA, 'w'))
    for p in load():
        print(p['name'], f"{p['w']}x{p['h']}", len(p['nets']))
    total, bad = check_all()
    print(f'{total} networks, {bad} bad ({time.time() - t:.1f}s)')
