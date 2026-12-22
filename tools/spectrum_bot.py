"""spectrum_bot.py - plays Spectrum against the computer. Reads the board
shown, finds its own legal moves with a Python copy of the rules, and picks
one: 'random', 'greedy' (most flips) or 'corners' (corners first, then edges,
avoiding the squares next to empty corners)."""
import random

DIRS = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]


def flips(b, pos, side):
    if b[pos]:
        return []
    opp = 3 - side
    x0, y0 = pos % 8, pos // 8
    out = []
    for dx, dy in DIRS:
        x, y, line = x0 + dx, y0 + dy, []
        while 0 <= x < 8 and 0 <= y < 8 and b[y * 8 + x] == opp:
            line.append(y * 8 + x)
            x, y = x + dx, y + dy
        if line and 0 <= x < 8 and 0 <= y < 8 and b[y * 8 + x] == side:
            out += line
    return out


def apply(b, pos, side):
    b = list(b)
    for p in flips(b, pos, side):
        b[p] = side
    b[pos] = side
    return b


def choose(b, style, rng):
    moves = [p for p in range(64) if flips(b, p, 1)]
    if not moves:
        return None
    if style == 'random':
        return rng.choice(moves)
    if style == 'greedy':
        return max(moves, key=lambda p: (len(flips(b, p, 1)), rng.random()))
    corners = {0, 7, 56, 63}
    bad = {9: 0, 14: 7, 49: 56, 54: 63, 1: 0, 8: 0, 6: 7, 15: 7, 48: 56, 57: 56, 55: 63, 62: 63}

    def score(p):
        s = len(flips(b, p, 1))
        if p in corners:
            s += 100
        elif p in bad and not b[bad[p]]:
            s -= 50
        elif p % 8 in (0, 7) or p // 8 in (0, 7):
            s += 10
        return (s, rng.random())
    return max(moves, key=score)


def play(g, style='corners', rng=None, limit=60 * 60 * 10):
    """Play one game to the end; returns (you, cpu) discs, or None if stuck."""
    rng = rng or random.Random(1)
    start = g.frames
    while not g['wSpEnd'] and g.frames - start < limit:
        if g['wSpTurn'] != 1 or not g['wSpCan'] or g['wSpPause']:
            g.tick(4)
            continue
        b = g.bytes('wSpB', 64)
        mv = choose(b, style, rng)
        if mv is None:
            g.tick(4)
            continue
        x, y = mv % 8, mv // 8
        for axis, want, plus, minus in (('wSpCX', x, 'right', 'left'), ('wSpCY', y, 'down', 'up')):
            for _ in range(10):
                cur = g[axis]
                if cur == want:
                    break
                fwd = (want - cur) % 8
                g.press(plus if fwd <= 8 - fwd else minus, 2, 2)
        want = apply(b, mv, 1)
        g.press('a', 2, 2)
        got = g.bytes('wSpB', 64)
        if g['wSpTurn'] == 2 and got != want:
            raise AssertionError(f'the move at {mv} flipped the wrong discs')
    if not g['wSpEnd']:
        return None
    return g['wSpYou'], g['wSpCpu']
