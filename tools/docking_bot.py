"""docking_bot.py - a Docking pilot that flies by the screen.

It reads the capsule's place from its sprite and its speed from the
readouts on the bottom row, and flies with the same pilot as
tools/docking.py (with a reaction lag if asked), one frame at a time.
"""
import docking as dk

KEYS = ('right', 'left', 'up', 'down')


def text(g, row, col, n):
    base = g.SYMS['wMapT'] + row * 32 + col
    return ''.join(chr(g.m[base + i] + 32) for i in range(n))


def readout(s):
    v = int(s[1:3])
    return -v if s[0] == '-' else v


def shown(g):
    oam = g.SYMS['ShadowOAM']
    y, x = g.m[oam] - 16, g.m[oam + 1] - 8
    return x, y, readout(text(g, 17, 2, 3)), readout(text(g, 17, 8, 3))


def set_keys(g, keys):
    for k in KEYS:
        if k in keys:
            g.hold(k)
        else:
            g.let_go(k)


def fly(g, lag=0, care=1.0, limit=3600):
    """Fly the open approach. Returns the end ('docked', 'crashed', 'too
    fast', 'drifted' or None if it ran out of time) and the fuel left."""
    a = dk.APPROACHES[g['wDkPuz']]
    p = dk.Pilot(a, lag, care)
    g.dk_keys = []
    for _ in range(limit):
        if g['wDkEnd']:
            break
        keys = p.keys(shown(g))
        g.dk_keys.append(keys)
        set_keys(g, keys)
        g.tick()
    for k in KEYS:
        g.let_go(k)
    g.tick(2)
    end = {0: None, 1: 'docked', 2: 'crashed', 3: 'too fast', 4: 'drifted'}[g['wDkEnd']]
    return end, g.word('wDkFuel')
