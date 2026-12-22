"""Debris Sweep: a hidden-hazard grid. Clear every cell that holds no debris;
a number tells how many of the 8 neighbours hold debris."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402

LABEL = 'Sweep'
ASM = 'src/games/sweep.asm'

SIZES = [('SMALL ', 10, 8, 10), ('MEDIUM', 16, 12, 30), ('LARGE ', 20, 16, 60)]
T = dict(BLANK=0, HIDDEN=1, FLAG=2, OPEN=3, NUM=4, HIT=12, DEBRIS=13, WRONG=14, CUR=15)


def P(*cols):
    return [art.rgb(*c) for c in cols]


def hidden(flag=False):
    px = [[0] * 8 for _ in range(8)]
    for k in range(8):
        px[0][k] = 1
        px[k][0] = 1
        px[7][k] = 2
        px[k][7] = 2
    if flag:
        for y in range(2, 6):
            px[y][3] = 2
        for y, w in ((2, 3), (3, 2)):
            for x in range(4, 4 + w):
                px[y][x] = 3
        px[6][2] = px[6][3] = px[6][4] = 2
    return art.tile8(px)


def opened(n=0):
    px = [[0] * 8 for _ in range(8)]
    for k in range(8):
        px[0][k] = 1
        px[k][0] = 1
    if n:
        g = art.glyph(str(n))
        for y in range(7):
            for x in range(5):
                if g[y][x]:
                    px[y + 1][x + 2] = 3
    return art.tile8(px)


def debris(bg_line=True):
    px = art.grid([
        '........',
        '...2....',
        '..2322..',
        '.233332.',
        '.123331.',
        '..1332..',
        '...11...',
        '........',
    ])
    if bg_line:
        for k in range(8):
            px[0][k] = px[0][k] or 0
    return art.tile8(px)


def wrong():
    px = [[0] * 8 for _ in range(8)]
    for k in range(8):
        px[0][k] = 1
        px[k][0] = 1
        px[7][k] = 2
        px[k][7] = 2
    for k in range(2, 6):
        px[k][k] = 3
        px[k][7 - k] = 3
    return art.tile8(px)


def build(defs):
    for k, v in T.items():
        defs[f'DS_T_{k}'] = v
    tiles = [[0] * 16, hidden(), hidden(True), opened()]
    tiles += [opened(n) for n in range(1, 9)]
    tiles += [debris(), debris(), wrong()]
    import games.survey as sv
    tiles.append(sv.corner_tile())
    assert len(tiles) == T['CUR'] + 1
    lines = tiles_blob('DsTiles', tiles)
    open_bg, open_line = (5, 7, 13), (9, 11, 19)
    pals = (art.DESK +
            P((14, 16, 23), (22, 24, 29), (6, 8, 13), (31, 8, 6)) +        # 1 hidden, flag
            P(open_bg, open_line, open_line, (12, 20, 31)) +                # 2 empty and 1
            P(open_bg, open_line, open_line, (10, 27, 12)) +                # 3 two
            P(open_bg, open_line, open_line, (31, 10, 8)) +                 # 4 three
            P(open_bg, open_line, open_line, (31, 24, 8)) +                 # 5 four and up
            P((26, 4, 4), (12, 12, 14), (20, 20, 22), (4, 4, 6)) +          # 6 the hit
            art.AMBER)
    lines += ['DsPals:'] + dw_lines(pals)
    lines += ['DsObjPal:'] + dw_lines(P((0, 0, 0), (31, 20, 4), (31, 26, 8), (31, 12, 2)))
    lines += ['DsNumPal:'] + db_lines([2, 2, 3, 4, 5, 5, 5, 5, 5])
    lines += ['DsSizes:']
    for name, w, h, m in SIZES:
        lines += [f'    db {w}, {h}, {m}, {(20 - w) // 2}, {2 + (16 - h) // 2}', f'    dw TxtDsSize{name.strip()}']
    for name, w, h, m in SIZES:
        lines += [f'TxtDsSize{name.strip()}:', f'    db "{name} {w}X{h}", 0']
    for label, s in (('TxtDsTitle', 'DEBRIS SWEEP'), ('TxtDsDebris', 'DEBRIS'),
                     ('TxtDsTime', 'TIME'), ('TxtDsBest', 'BEST'), ('TxtDsNone', '--:--'),
                     ('TxtDsHelp1', 'A:REVEAL B:FLAG'), ('TxtDsHelp2', 'A ON A NUMBER: CLEAR'),
                     ('TxtDsHelp3', 'ITS NEIGHBOURS'),
                     ('TxtDsPause1', 'PAUSED  A:RESUME    '), ('TxtDsPause2', 'SEL:RESTART B:QUIT  '),
                     ('TxtDsLost1', 'COLLISION!          '), ('TxtDsWon1', 'SECTOR CLEAR        '),
                     ('TxtDsEnd2', 'A:AGAIN  B:BACK     '), ('TxtDsNewBest', 'NEW BEST'),
                     ('TxtDsClears', 'CLEARED '), ('TxtBlank20Ds', '                    '), ('TxtDsSel', 'A:START  B:MENU')):
        lines += [f'{label}:', f'    db "{s}", 0']
    defs['DS_SIZES'] = len(SIZES)
    return {'lines': lines}
