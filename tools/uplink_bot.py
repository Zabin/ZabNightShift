"""uplink_bot.py - an Uplink player that reads the tiles as shown (their
current turn), works out a turn for every tile that links the whole network
with no loose ends (backtracking with constraint checks), then turns them."""
import random

N, E, S, W = 1, 2, 4, 8
DIRS = [(N, 0, -1, S), (E, 1, 0, W), (S, 0, 1, N), (W, -1, 0, E)]


def rot(m, k=1):
    for _ in range(k):
        m = ((m << 1) | (m >> 3)) & 15
    return m


def solve(Wd, Hd, masks, src):
    n = Wd * Hd
    opts = []
    for i, m in enumerate(masks):
        x, y = i % Wd, i // Wd
        seen, o = set(), []
        for k in range(4):
            r = rot(m, k)
            if r in seen:
                continue
            seen.add(r)
            ok = True
            for bit, dx, dy, _ in DIRS:
                if r & bit and not (0 <= x + dx < Wd and 0 <= y + dy < Hd):
                    ok = False
            if ok:
                o.append((r, k))
        opts.append(o)
    choice = [None] * n
    order = sorted(range(n), key=lambda i: len(opts[i]))

    def consistent(i, r):
        x, y = i % Wd, i // Wd
        for bit, dx, dy, opp in DIRS:
            a, b = x + dx, y + dy
            if 0 <= a < Wd and 0 <= b < Hd:
                j = b * Wd + a
                if choice[j] is not None and bool(choice[j][0] & opp) != bool(r & bit):
                    return False
        return True

    def connected():
        seen, st = {src}, [src]
        while st:
            i = st.pop()
            x, y = i % Wd, i // Wd
            for bit, dx, dy, opp in DIRS:
                if choice[i][0] & bit:
                    j = (y + dy) * Wd + x + dx
                    if choice[j][0] & opp and j not in seen:
                        seen.add(j)
                        st.append(j)
        return len(seen) == n

    # order by a scan from the top-left so constraints bite early
    order = list(range(n))

    def rec(k):
        if k == n:
            return connected()
        i = order[k]
        for r, t in opts[i]:
            if consistent(i, r):
                choice[i] = (r, t)
                if rec(k + 1):
                    return True
                choice[i] = None
        return False
    import sys
    sys.setrecursionlimit(10000)
    return [c[1] for c in choice] if rec(0) else None


def play(g, think=2, limit=60 * 60 * 10):
    """Solve the open network; returns frames used, or None."""
    start = g.frames
    Wd, Hd = g['wUlW'], g['wUlH']
    masks = g.bytes('wUlMask', Wd * Hd)
    turns = solve(Wd, Hd, masks, g['wUlSrc'])
    if turns is None:
        return None
    for i, t in enumerate(turns):
        if g['wUlDone']:
            break
        if t == 0:
            continue
        x, y = i % Wd, i // Wd
        for axis, want, size, plus, minus in (('wUlCX', x, Wd, 'right', 'left'), ('wUlCY', y, Hd, 'down', 'up')):
            for _ in range(20):
                cur = g[axis]
                if cur == want:
                    break
                fwd = (want - cur) % size
                g.press(plus if fwd <= size - fwd else minus, 2, 1)
                g.tick(think)
        for _ in range(t if t < 3 else 1):
            g.press('a' if t < 3 else 'b', 2, 2)
            g.tick(think)
    g.tick(4)
    return g.frames - start if g['wUlDone'] else None
