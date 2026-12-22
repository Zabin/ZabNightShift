"""tracking_bot.py - a Tracking Pass player with a human reaction lag: it
steers toward where it saw the satellite `lag` frames ago, lets go inside a
small dead band, and boosts when far behind if the heat bar allows."""
from collections import deque


def pix(g, name):
    return g.word(name) >> 4


def play_shift(g, lag=12, dead=2, boost_at=14, limit=60 * 60 * 10):
    """Play the 5 passes of a shift; returns the % of each pass."""
    start = g.frames
    seen = deque(maxlen=lag + 1)
    pcts = []
    while g.frames - start < limit:
        ph = g['wTpPhase']
        if ph == 0:
            g.let_go()
            g.press('a', 2, 2)
            continue
        if ph == 3:
            g.let_go()
            pcts.append(g['wTpShowPct'])
            g.press('a', 2, 2)
            continue
        if ph == 4:
            g.let_go()
            return pcts, g['wTpShowPct']
        seen.append((g['wTpSX'], g['wTpSY']))
        tx, ty = seen[0]
        rx, ry = pix(g, 'wTpRX'), pix(g, 'wTpRY')
        want = set()
        if tx > rx + dead:
            want.add('right')
        elif tx < rx - dead:
            want.add('left')
        if ty > ry + dead:
            want.add('down')
        elif ty < ry - dead:
            want.add('up')
        if max(abs(tx - rx), abs(ty - ry)) > boost_at and g['wTpHeat'] < 200 and not g['wTpOver']:
            want.add('a')
        for b in list(g.held):
            if b not in want:
                g.let_go(b)
        for b in want:
            g.hold(b)
        g.tick()
    return pcts, None
