"""Docking: fly a drifting capsule into the docking box in front of a port,
slow enough to latch. The d-pad fires thrusters (fuel runs down); nothing
slows the capsule but thrust the other way. Ten approaches (tools/docking.py
holds them, the physics, and a pilot that docks every one)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
import docking as dk   # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402

LABEL = 'Docking'
ASM = 'src/games/docking.asm'
STRIDE = 96


def g(rows):
    return [[int(ch) if ch.isdigit() else 0 for ch in r] for r in rows]


STARS = [g(['........', '........', '........', '....1...', '........', '........', '........', '........']),
         g(['........', '.2......', '........', '........', '........', '......1.', '........', '........']),
         g(['........', '........', '.....1..', '........', '..3.....', '........', '........', '........'])]
PANEL = g(['33333332',
           '32222221',
           '32322321',
           '32222221',
           '32222221',
           '32322321',
           '32222221',
           '21111111'])
ROCK = [g(['..1222..', '.123332.', '12333332', '12332232', '12333321', '.1233321', '..11221.', '........']),
        g(['........', '.1221...', '123321..', '1233221.', '.1233321', '.122332.', '..1111..', '........'])]
CORNER = g(['33.33.33', '3.......', '........', '3.......', '3.......', '........', '3.......', '3.......'])
SHIP = g(['..3333..',
          '.322223.',
          '32211223',
          '32211223',
          '32222223',
          '32222223',
          '.322223.',
          '..2..2..'])
FLAME = g(['........', '........', '.1......', '1223....', '1223....', '.1......', '........', '........'])
BURST = g(['1..2..1.', '.1.2.1..', '..323...', '2233322.', '..323...', '.1.2.1..', '1..2..1.', '........'])


def flip_h(px):
    return [list(reversed(r)) for r in px]


def bar_tile(n):
    px = [[0] * 8 for _ in range(8)]
    for x in range(8):
        px[1][x] = px[6][x] = 1
    for x in range(n):
        for y in range(2, 6):
            px[y][x] = 3
    return px


def build(defs):
    t8 = art.tile8
    tiles = [t8([[0] * 8 for _ in range(8)])]
    defs['DK_T_STAR'] = len(tiles)
    tiles += [t8(p) for p in STARS]
    defs['DK_T_PANEL'] = len(tiles)
    tiles.append(t8(PANEL))
    defs['DK_T_ROCK'] = len(tiles)
    tiles += [t8(p) for p in ROCK]
    defs['DK_T_CORNER'] = len(tiles)         # top-left; the others flip it
    tiles.append(t8(CORNER))
    tiles.append(t8(flip_h(CORNER)))
    tiles.append(t8(list(reversed(CORNER))))
    tiles.append(t8(flip_h(list(reversed(CORNER)))))
    defs['DK_T_BAR'] = len(tiles)
    tiles += [t8(bar_tile(n)) for n in range(9)]
    defs['DK_T_SHIP'] = len(tiles)
    tiles.append(t8(SHIP))
    defs['DK_T_FLAME'] = len(tiles)          # pointing left (behind a capsule going right)
    tiles.append(t8(FLAME))
    rot = [[FLAME[x][y] for x in range(8)] for y in range(8)]   # pointing up
    defs['DK_T_FLAMEV'] = len(tiles)
    tiles.append(t8(rot))
    defs['DK_T_BURST'] = len(tiles)
    tiles.append(t8(BURST))
    lines = tiles_blob('DkTiles', tiles)
    nv = art.NAVY

    def p(*cols):
        return [art.rgb(*c) for c in cols]
    pals = (p(nv, (8, 9, 14), (18, 19, 24), (28, 28, 31)) +         # 0 space
            p(nv, (8, 9, 12), (14, 15, 18), (22, 23, 26)) +         # 1 the station
            p(nv, (10, 6, 3), (16, 11, 6), (24, 18, 11)) +          # 2 debris
            p(nv, (14, 10, 2), (24, 17, 4), (31, 26, 8)) +          # 3 the docking box
            p(nv, (4, 12, 6), (8, 20, 10), (14, 30, 16)) +          # 4 fuel and safe speed
            art.DESK + art.DIM + art.AMBER)
    lines += ['DkPals:'] + dw_lines(pals)
    lines += ['DkObjPals:'] + dw_lines([art.rgb(*c) for c in ((0, 0, 0), (31, 31, 31), (16, 18, 22), (6, 22, 31))] +
                                       [art.rgb(*c) for c in ((0, 0, 0), (31, 30, 8), (31, 18, 4), (28, 6, 2))])
    defs['DK_LEVELS'] = len(dk.APPROACHES)
    defs['DK_SAFE'] = dk.SAFE
    defs['DK_ACC'] = dk.ACC
    defs['DK_VMAX'] = dk.VMAX
    # every approach: STRIDE bytes (see docking.asm)
    lines += ['DkData:']
    for a in dk.APPROACHES:
        rects = dk.rects_px(a)
        assert len(rects) <= 8
        rec = [len(rects)]
        for r in rects + [(0, 0, 0, 0)] * (8 - len(rects)):
            rec += list(r)
        rec += list(dk.dock_px(a))
        rec += [a['start'][0], a['start'][1] + 8]
        for v in a['vel']:
            rec += [v & 0xFF, (v >> 8) & 0xFF]
        rec += [c & 0xFF for c in a['cur']]
        rec += [a['fuel'] & 0xFF, a['fuel'] >> 8, a['fuel'] // 80 + (1 if a['fuel'] % 80 else 0)]
        draws = [(1,) + r for r in a['station']] + [(2,) + r for r in a['debris']]
        rec += [len(draws)]
        for d in draws:
            rec += list(d)
        assert len(rec) <= STRIDE
        lines += db_lines(rec + [0] * (STRIDE - len(rec)))
    lines += ['DkNames:'] + [f'    dw TxtDkName{i}' for i in range(len(dk.APPROACHES))]
    for i, a in enumerate(dk.APPROACHES):
        lines += [f'TxtDkName{i}:', f'    db "{a["name"]}", 0']
    for label, s in (('TxtDkTitle', 'DOCKING'), ('TxtDkDocked', 'DOCKED '), ('TxtDkOf', '/10'),
                     ('TxtDkFuel', 'FUEL'), ('TxtDkVX', 'VX'), ('TxtDkVY', 'VY'), ('TxtDkSafe', 'SAFE 5'),
                     ('TxtDkHelp1', 'D-PAD: THRUSTERS'), ('TxtDkHelp2', 'DOCK IN THE BOX SLOWER'),
                     ('TxtDkHelp3', 'THAN 5 EACH WAY'),
                     ('TxtDkListFoot', 'A:FLY  B:MENU       '),
                     ('TxtDkPause1', 'PAUSED  A:RESUME    '), ('TxtDkPause2', 'SEL:RETRY B:LIST    '),
                     ('TxtDkWin1', 'DOCKED!             '), ('TxtDkWin2', 'A:NEXT  B:LIST      '),
                     ('TxtDkCrash', 'CRASHED             '), ('TxtDkFast', 'TOO FAST: BOUNCED   '),
                     ('TxtDkDrift', 'DRIFTED AWAY        '), ('TxtDkLost2', 'A:RETRY B:LIST      '),
                     ('TxtDkStars0', '   '), ('TxtDkStars1', '*  '), ('TxtDkStars2', '** '), ('TxtDkStars3', '***'),
                     ('TxtDkBlank', '                    ')):
        lines += [f'{label}:', f'    db "{s}", 0']
    return {'lines': lines}
