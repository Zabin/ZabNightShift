"""Tracking Pass: keep the antenna on a satellite crossing the sky.

The screen is a sky plot as tracking software draws it: the horizon is the
outer ring, the zenith is the centre, north is up. A real pass is slow near
the horizon and fast overhead, so the paths below are worked out from orbit
geometry (a 550 km orbit over a round Earth) and sampled evenly in time."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402

LABEL = 'Tracking'
ASM = 'src/games/tracking.asm'

CX, CY, RAD = 80, 72, 58
R_EARTH, ALT = 6371.0, 550.0
# max elevation (degrees) and the heading of the pass, for passes 1-5 of a shift
PASSES = [(28, 70), (52, 300), (75, 20), (40, 200), (86, 120)]
POINTS = 256


def elevation(g):
    """Elevation (deg) of the satellite at ground distance g (km)."""
    a = g / R_EARTH
    return math.degrees(math.atan2(math.cos(a) - R_EARTH / (R_EARTH + ALT), math.sin(a) + 1e-9))


def offset_for(max_el):
    lo, hi = 0.0, 3000.0
    for _ in range(60):
        mid = (lo + hi) / 2
        if elevation(mid) > max_el:
            lo = mid
        else:
            hi = mid
    return lo


def pass_points(max_el, heading):
    d = offset_for(max_el)
    # how far along the track the satellite is above the horizon
    lo, hi = 0.0, 4000.0
    for _ in range(60):
        mid = (lo + hi) / 2
        if elevation(math.hypot(mid, d)) > 0:
            lo = mid
        else:
            hi = mid
    s_max = lo
    pts = []
    h = math.radians(heading)
    for k in range(POINTS):
        s = -s_max + 2 * s_max * k / (POINTS - 1)
        el = max(0.0, elevation(math.hypot(s, d)))
        az = math.atan2(s, d)                  # in the pass's own frame
        az += h
        r = RAD * (90 - el) / 90
        x = CX + r * math.sin(az)
        y = CY - r * math.cos(az)
        pts.append((round(x), round(y)))
    return pts


def sky_plot():
    c = art.Canvas(160, 144)
    for el, col in ((0, 2), (30, 1), (60, 1)):
        r = RAD * (90 - el) / 90
        for k in range(720):
            a = 2 * math.pi * k / 720
            c.dot(CX + r * math.cos(a), CY + r * math.sin(a), col)
    for k in range(-RAD, RAD + 1, 2):
        c.dot(CX + k, CY, 1)
        c.dot(CX, CY + k, 1)
    return c


def build(defs):
    plot = sky_plot()
    tiles, index = [[0] * 16], {}
    index[tuple([0] * 16)] = 0
    mp = []
    for ty in range(18):
        row = []
        for tx in range(20):
            t = tuple(art.tile8(plot.p, tx * 8, ty * 8))
            if t not in index:
                index[t] = len(tiles)
                tiles.append(list(t))
            row.append(index[t])
        mp.append(row + [0] * 12)
    defs['TP_PLOT_TILES'] = len(tiles)
    assert len(tiles) < 200, len(tiles)
    sat = art.grid([
        '........',
        '22.3.22.',
        '22333222',
        '22.3.22.',
        '...1....',
        '........',
        '........',
        '........',
    ])
    import games.survey as sv
    defs['TP_T_SAT'] = len(tiles)
    tiles.append(art.tile8(sat))
    defs['TP_T_CUR'] = len(tiles)
    tiles.append(sv.corner_tile())
    defs['TP_T_BAR'] = len(tiles)
    for k in range(9):                          # a bar tile filled k pixels
        px = [[1 if 1 <= y <= 6 else 0 for x in range(8)] for y in range(8)]
        for y in range(1, 7):
            for x in range(k):
                px[y][x] = 3
        tiles.append(art.tile8(px))
    lines = tiles_blob('TpTiles', tiles)
    lines += ['TpMap:'] + db_lines(sum(mp, []))
    sky, ring = (1, 3, 6), (3, 10, 6)
    pals = (art.DESK +
            [art.rgb(*c) for c in (sky, (2, 7, 5), (4, 16, 9), (10, 31, 14))] +     # 1 the plot
            [art.rgb(*c) for c in (art.NAVY, (6, 8, 14), (12, 14, 22), (10, 31, 14))] +  # 2 bar, data
            [art.rgb(*c) for c in (art.NAVY, (6, 8, 14), (12, 14, 22), (31, 10, 6))] +   # 3 bar, heat
            art.DIM + art.DESK + art.DESK + art.AMBER)
    lines += ['TpPals:'] + dw_lines(pals)
    lines += ['TpObjPals:'] + dw_lines(
        [art.rgb(*c) for c in ((0, 0, 0), (31, 31, 31), (20, 22, 28), (31, 26, 8))] +    # 0 satellite
        [art.rgb(*c) for c in ((0, 0, 0), (31, 20, 4), (31, 26, 8), (31, 12, 2))] +      # 1 reticle
        [art.rgb(*c) for c in ((0, 0, 0), (8, 31, 12), (20, 31, 20), (8, 31, 12))])      # 2 locked
    for i, (el, hd) in enumerate(PASSES):
        pts = pass_points(el, hd)
        lines += [f'TpPass{i}:'] + db_lines([v for p in pts for v in p])
    lines += ['TpPassTable:'] + [f'    dw TpPass{i}' for i in range(len(PASSES))]
    lines += ['TpMaxEl:'] + db_lines([el for el, _ in PASSES])
    # frames each pass lasts: the shift gets busier
    dur = [960, 840, 740, 660, 600]
    lines += ['TpSpeed:'] + dw_lines([round(65536 / d) for d in dur])
    lines += ['TpUnit:'] + db_lines([(2 * d) // 100 for d in dur])
    defs['TP_PASSES'] = len(PASSES)
    for label, s in (('TxtTpTitle', 'TRACKING PASS'), ('TxtTpPass', 'PASS '), ('TxtTpOf', ' OF 5'),
                     ('TxtTpMaxEl', 'MAX ELEVATION '), ('TxtTpReady', 'A:READY  B:MENU'),
                     ('TxtTpHelp1', 'KEEP THE ANTENNA ON'), ('TxtTpHelp2', 'THE SATELLITE. HOLD'),
                     ('TxtTpHelp3', 'A TO SLEW FASTER,'), ('TxtTpHelp4', 'BUT WATCH THE HEAT.'),
                     ('TxtTpAos', 'AOS IN '), ('TxtTpLock', 'LOCK  '), ('TxtTpNoLock', '      '),
                     ('TxtTpData', 'DATA'), ('TxtTpHeat', 'HEAT'), ('TxtTpLos', 'LOS. DATA '),
                     ('TxtTpNext', 'A:NEXT PASS'), ('TxtTpShift', 'SHIFT DONE: '),
                     ('TxtTpBest', 'BEST '), ('TxtTpAgain', 'A:AGAIN  B:MENU'),
                     ('TxtTpNewBest', 'NEW BEST!'), ('TxtTpPct', '%'),
                     ('TxtTpBlank', '                    '), ('TxtTpStatus', 'BEST SHIFT ')):
        lines += [f'{label}:', f'    db "{s}", 0']
    return {'lines': lines}
