"""Spectrum: an 8x8 flipping-disc board game against the station computer,
themed as claiming radio channels. Place a disc so it brackets a line of the
other side's discs; they flip to your colour."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402

LABEL = 'Spectrum'
ASM = 'src/games/spectrum.asm'

WEIGHTS = [
    100, -20, 10, 5, 5, 10, -20, 100,
    -20, -50, -2, -2, -2, -2, -50, -20,
    10, -2, 1, 1, 1, 1, -2, 10,
    5, -2, 1, 0, 0, 1, -2, 5,
    5, -2, 1, 0, 0, 1, -2, 5,
    10, -2, 1, 1, 1, 1, -2, 10,
    -20, -50, -2, -2, -2, -2, -50, -20,
    100, -20, 10, 5, 5, 10, -20, 100,
]
LEVELS = ['CADET    ', 'OFFICER  ', 'COMMANDER']


def cell(kind):
    """16x16: 0 panel, 1 grid; kind 0 empty, 1 your disc (2), 2 the computer's (3), 3 hint."""
    c = art.Canvas(16, 16)
    for k in range(16):
        c.p[0][k] = 1
        c.p[k][0] = 1
    if kind in (1, 2):
        col = 2 if kind == 1 else 3
        c.disc(8, 8, 6.2, col)
        c.ring(8, 8, 4.6, 6.2, col)
        # a small highlight
        c.dot(6, 5, 1)
        c.dot(5, 6, 1)
    elif kind == 3:
        c.disc(8, 8, 1.8, 1)
    return [art.tile8(c.p, x, y) for y in (0, 8) for x in (0, 8)]


def build(defs):
    tiles = [[0] * 16]
    for kind in range(4):
        tiles += cell(kind)
    import games.survey as sv
    defs['SP_T_CELL'] = 1
    defs['SP_T_CUR'] = len(tiles)
    tiles.append(sv.corner_tile())
    # a disc in a tile for the score line
    for kind in (1, 2):
        c = art.Canvas(8, 8)
        c.disc(4, 4, 3.2, 2 if kind == 1 else 3)
        tiles.append(art.tile8(c.p))
    defs['SP_T_SMALL'] = len(tiles) - 2
    lines = tiles_blob('SpTiles', tiles)
    board, grid = (3, 9, 8), (6, 15, 12)
    you, cpu = (12, 22, 31), (31, 22, 6)
    pals = (art.DESK +
            [art.rgb(*c) for c in (board, grid, you, cpu)] +            # 1 board
            [art.rgb(*c) for c in ((7, 16, 13), (10, 22, 17), you, cpu)] +  # 2 the last move
            [art.rgb(*c) for c in (art.NAVY, grid, you, cpu)] +         # 3 the score discs
            art.DESK + art.DESK + art.DESK + art.AMBER)
    lines += ['SpPals:'] + dw_lines(pals)
    lines += ['SpObjPal:'] + dw_lines([art.rgb(*c) for c in ((0, 0, 0), (31, 31, 31), (31, 26, 8), (31, 31, 31))])
    lines += ['SpWeights:'] + db_lines([w & 0xFF for w in WEIGHTS])
    lines += ['SpDirs:'] + db_lines([b & 0xFF for d in ((-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0),
                                                        (-1, 1), (0, 1), (1, 1)) for b in d])
    lines += ['SpLevelNames:'] + [f'    dw TxtSpLevel{i}' for i in range(3)]
    for i, n in enumerate(LEVELS):
        lines += [f'TxtSpLevel{i}:', f'    db "{n}", 0']
    for label, s in (('TxtSpTitle', 'SPECTRUM'), ('TxtSpRecord', 'WON LOST'),
                     ('TxtSpHelp1', 'PLACE A DISC SO IT'), ('TxtSpHelp2', 'BRACKETS A LINE OF'),
                     ('TxtSpHelp3', 'THE OTHER COLOUR.'), ('TxtSpHelp4', 'B SHOWS YOUR MOVES.'),
                     ('TxtSpSel', 'A:START  B:MENU'), ('TxtSpYou', 'YOU'), ('TxtSpCpu', 'CPU'),
                     ('TxtSpYourMove', 'YOUR MOVE           '), ('TxtSpThinking', 'COMPUTER THINKING   '),
                     ('TxtSpYouPass', 'NO MOVE FOR YOU     '), ('TxtSpCpuPass', 'COMPUTER PASSES     '),
                     ('TxtSpWin', 'YOU WIN! A:AGAIN    '), ('TxtSpLose', 'COMPUTER WINS A:NEW '),
                     ('TxtSpDraw', 'A DRAW. A:AGAIN     '),
                     ('TxtSpPause', 'A:GO SEL:NEW B:QUIT '),
                     ('TxtSpWins', 'WINS '), ('TxtSpBlank', '                    ')):
        lines += [f'{label}:', f'    db "{s}", 0']
    return {'lines': lines}
