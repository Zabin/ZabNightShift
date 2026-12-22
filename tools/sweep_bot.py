"""sweep_bot.py - a Debris Sweep player that uses only what the screen shows:
which cells are open, their numbers, and its own flags. It clears provable
cells, flags provable debris, and when stuck guesses the cell least likely
to hold debris."""
import random


def view(g):
    W, H = g['wDsW'], g['wDsH']
    raw = g.bytes('wDsCell', W * H)
    cells = []
    for v in raw:
        if v & 0x20:
            cells.append(v & 0x0F)          # open: its number
        elif v & 0x40:
            cells.append('F')
        else:
            cells.append(None)              # closed
    return W, H, cells


def neighbours(W, H, i):
    x, y = i % W, i // W
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dx or dy:
                a, b = x + dx, y + dy
                if 0 <= a < W and 0 <= b < H:
                    yield b * W + a


def decide(W, H, cells, rng):
    """(safe set, debris set, guess) from what is visible."""
    safe, mines = set(), set()
    cons = []
    for i, c in enumerate(cells):
        if isinstance(c, int) and c > 0:
            hid = [j for j in neighbours(W, H, i) if cells[j] is None]
            fl = sum(1 for j in neighbours(W, H, i) if cells[j] == 'F')
            if hid:
                cons.append((frozenset(hid), c - fl))
    for hid, need in cons:
        if need == 0:
            safe |= hid
        elif need == len(hid):
            mines |= hid
    if not safe and not mines:
        for a, na in cons:
            for b, nb in cons:
                if a < b:
                    d = b - a
                    if nb - na == 0:
                        safe |= d
                    elif nb - na == len(d):
                        mines |= d
    guess = None
    if not safe and not mines:
        closed = [i for i, c in enumerate(cells) if c is None]
        if closed:
            risk = {}
            for hid, need in cons:
                for j in hid:
                    risk[j] = max(risk.get(j, 0), need / len(hid))
            rest = [i for i in closed if i not in risk]
            if rest:
                guess = rng.choice(rest)
            else:
                guess = min(closed, key=lambda j: (risk[j], rng.random()))
    return safe, mines, guess


def goto(g, x, y, think):
    W, H = g['wDsW'], g['wDsH']
    for axis, want, size, plus, minus in (('wDsCX', x, W, 'right', 'left'), ('wDsCY', y, H, 'down', 'up')):
        for _ in range(40):
            cur = g[axis]
            if cur == want:
                break
            fwd = (want - cur) % size
            g.press(plus if fwd <= size - fwd else minus, 2, 1)
            g.tick(think)


def play(g, rng=None, think=2, limit=60 * 60 * 20):
    """Play one field to the end. Returns ('won'|'lost'|'stuck', frames, guesses)."""
    rng = rng or random.Random(1)
    start = g.frames
    guesses = 0
    W, H = g['wDsW'], g['wDsH']
    goto(g, W // 2, H // 2, think)
    g.press('a', 2, 2)
    while g['wDsEnd'] == 0 and g.frames - start < limit:
        W, H, cells = view(g)
        safe, mines, guess = decide(W, H, cells, rng)
        for i in sorted(mines):
            if cells[i] is None:
                goto(g, i % W, i // W, think)
                g.press('b', 2, 2)
        for i in sorted(safe):
            if g['wDsEnd']:
                break
            if view(g)[2][i] is None:
                goto(g, i % W, i // W, think)
                g.press('a', 2, 2)
        if not safe and not mines:
            if guess is None:
                break
            guesses += 1
            goto(g, guess % W, guess // W, think)
            g.press('a', 2, 2)
    end = {0: 'stuck', 1: 'won', 2: 'lost'}[g['wDsEnd']]
    return end, g.frames - start, guesses
