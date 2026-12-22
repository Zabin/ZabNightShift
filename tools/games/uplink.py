"""Uplink: rotate the cable tiles so every terminal links back to the dish
with no loose ends. Each network is a random tree made on the Game Boy."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402

LABEL = 'Uplink'
ASM = 'src/games/uplink.asm'

SIZES = [('SMALL ', 5, 5), ('MEDIUM', 7, 7), ('LARGE ', 9, 8)]
N, E, S, W = 1, 2, 4, 8


def cell_pic(mask, source):
    """16x16: panel 0, rim 1, cable 2, boxes 3."""
    px = [[0] * 16 for _ in range(16)]
    for k in range(16):
        px[0][k] = 1
        px[k][0] = 1
    c0, c1 = 6, 9                     # the cable is 4 pixels wide (6-9)
    if mask & N:
        for y in range(0, 10):
            for x in range(c0, c1 + 1):
                px[y][x] = 2
    if mask & S:
        for y in range(6, 16):
            for x in range(c0, c1 + 1):
                px[y][x] = 2
    if mask & W:
        for x in range(0, 10):
            for y in range(c0, c1 + 1):
                px[y][x] = 2
    if mask & E:
        for x in range(6, 16):
            for y in range(c0, c1 + 1):
                px[y][x] = 2
    if source:
        c = art.Canvas(16, 16)
        c.p = px
        c.disc(7.5, 7.5, 5.2, 3)
        c.disc(7.5, 7.5, 3.4, 2)
        c.disc(7.5, 7.5, 1.4, 3)
    elif bin(mask).count('1') == 1:
        for y in range(4, 12):
            for x in range(4, 12):
                px[y][x] = 3 if (y in (4, 11) or x in (4, 11)) else 2
        for x in range(6, 10):
            px[7][x] = 3
    return px


def build(defs):
    tiles = [[0] * 16]
    tiles += [[0] * 16] * 15
    for source in (0, 1):
        for mask in range(16):
            px = cell_pic(mask, source)
            tiles += [art.tile8(px, x, y) for y in (0, 8) for x in (0, 8)]
    import games.survey as sv
    tiles.append(sv.corner_tile())
    defs['UL_T_CELL'] = 16
    defs['UL_T_CUR'] = len(tiles) - 1
    lines = tiles_blob('UlTiles', tiles)
    panel, rim = (4, 6, 11), (7, 9, 15)
    pals = (art.DESK +
            [art.rgb(*c) for c in (panel, rim, (11, 12, 16), (16, 17, 21))] +     # 1 dark
            [art.rgb(*c) for c in (panel, rim, (31, 22, 6), (31, 31, 28))] +      # 2 lit
            [art.rgb(*c) for c in (panel, rim, (8, 26, 31), (31, 31, 31))] +      # 3 all linked
            art.DESK + art.DESK + art.DESK + art.AMBER)
    lines += ['UlPals:'] + dw_lines(pals)
    lines += ['UlObjPal:'] + dw_lines([art.rgb(*c) for c in ((0, 0, 0), (31, 20, 4), (31, 26, 8), (31, 31, 31))])
    lines += ['UlSizes:']
    for name, w, h in SIZES:
        lines += [f'    db {w}, {h}, {(20 - 2 * w) // 2}, {2 + (16 - 2 * h) // 2}', f'    dw TxtUlSize{name.strip()}']
    for name, w, h in SIZES:
        lines += [f'TxtUlSize{name.strip()}:', f'    db "{name} {w}X{h}", 0']
    lines += ['UlRotCW:'] + db_lines([((m << 1) | (m >> 3)) & 15 for m in range(16)])
    lines += ['UlRotCCW:'] + db_lines([((m >> 1) | (m << 3)) & 15 for m in range(16)])
    lines += ['UlBits:'] + db_lines([bin(m).count('1') for m in range(16)])
    for label, s in (('TxtUlTitle', 'UPLINK'), ('TxtUlBest', 'BEST'), ('TxtUlNone', '--:--'),
                     ('TxtUlHelp1', 'TURN THE CABLES SO'), ('TxtUlHelp2', 'EVERY TERMINAL LINKS'),
                     ('TxtUlHelp3', 'TO THE DISH. A:TURN'), ('TxtUlHelp4', 'B:TURN BACK'),
                     ('TxtUlSel', 'A:START  B:MENU'), ('TxtUlLinked', 'LINKED'),
                     ('TxtUlTime', 'TIME'), ('TxtUlMoves', 'MOVES'),
                     ('TxtUlPause1', 'PAUSED  A:RESUME    '), ('TxtUlPause2', 'SEL:NEW NET B:QUIT  '),
                     ('TxtUlWon1', 'UPLINK ESTABLISHED  '), ('TxtUlWon2', 'A:NEW  B:BACK       '),
                     ('TxtUlNewBest', 'BEST!'), ('TxtUlNets', 'NETWORKS '),
                     ('TxtUlBlank', '                    ')):
        lines += [f'{label}:', f'    db "{s}", 0']
    defs['UL_SIZES'] = len(SIZES)
    return {'lines': lines}
