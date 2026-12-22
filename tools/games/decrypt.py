"""Decrypt: find a hidden code of 4 symbols (from 6) in 10 tries. Each try
gets a mark for every symbol in the right place, and a hollow mark for every
right symbol in the wrong place."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402

LABEL = 'Decrypt'
ASM = 'src/games/decrypt.asm'

SHAPES = {
    'circle': ['..####..', '.######.', '########', '########', '########', '########', '.######.', '..####..'],
    'square': ['........', '.######.', '.######.', '.######.', '.######.', '.######.', '.######.', '........'],
    'triangle': ['...##...', '...##...', '..####..', '..####..', '.######.', '.######.', '########', '........'],
    'diamond': ['...##...', '..####..', '.######.', '########', '.######.', '..####..', '...##...', '........'],
    'star': ['...##...', '...##...', '########', '.######.', '..####..', '.##..##.', '.#....#.', '........'],
    'cross': ['..####..', '..####..', '########', '########', '########', '..####..', '..####..', '........'],
}
COLOURS = [(31, 8, 8), (8, 18, 31), (31, 26, 4), (8, 26, 10), (24, 10, 31), (31, 31, 31)]


def shape_tile(rows):
    px = [[3 if c == '#' else 0 for c in r] for r in rows]
    # a darker rim (colour 2) on the bottom-right edge for depth
    for y in range(8):
        for x in range(8):
            if px[y][x] == 3 and ((y + 1 < 8 and px[y + 1][x] == 0) or y == 7):
                px[y][x] = 2
    return art.tile8(px)


def slot_tile():
    px = [[0] * 8 for _ in range(8)]
    for k in range(1, 7):
        px[1][k] = px[6][k] = px[k][1] = px[k][6] = 1
    return art.tile8(px)


def peg_tile(exact, part):
    """Four marks in a 2x2: exact = solid (3), part = hollow (2), none = dot (1)."""
    px = [[0] * 8 for _ in range(8)]
    kinds = [3] * exact + [2] * part + [1] * (4 - exact - part)
    for k, kind in enumerate(kinds):
        ox, oy = (k % 2) * 4, (k // 2) * 4
        if kind == 3:
            for y in range(3):
                for x in range(3):
                    px[oy + y][ox + x] = 3
        elif kind == 2:
            for y in range(3):
                for x in range(3):
                    if (x, y) != (1, 1):
                        px[oy + y][ox + x] = 2
        else:
            px[oy + 1][ox + 1] = 1
    return art.tile8(px)


def build(defs):
    tiles = [[0] * 16, slot_tile()]
    for name in SHAPES:
        tiles.append(shape_tile(SHAPES[name]))
    defs['DC_T_SLOT'] = 1
    defs['DC_T_SYM'] = 2
    defs['DC_T_PEG'] = len(tiles)
    for e in range(5):
        for p in range(5):
            tiles.append(peg_tile(e, p) if e + p <= 4 else [0] * 16)
    import games.survey as sv
    defs['DC_T_CUR'] = len(tiles)
    tiles.append(sv.corner_tile())
    lines = tiles_blob('DcTiles', tiles)
    pals = art.DESK[:]
    for c in COLOURS:
        dark = tuple(max(0, v - 10) for v in c)
        pals += [art.rgb(*art.NAVY), art.rgb(8, 10, 16), art.rgb(*dark), art.rgb(*c)]
    pals += art.AMBER
    lines += ['DcPals:'] + dw_lines(pals)
    lines += ['DcObjPal:'] + dw_lines([art.rgb(*c) for c in ((0, 0, 0), (31, 20, 4), (31, 26, 8), (31, 31, 31))])
    # the feedback pegs sit in palette 0: solid white, hollow grey, dot dim
    for label, s in (('TxtDcTitle', 'DECRYPT'), ('TxtDcStd', 'STANDARD'), ('TxtDcHard', 'HARD'),
                     ('TxtDcStdHelp', 'NO SYMBOL TWICE'), ('TxtDcHardHelp', 'SYMBOLS MAY REPEAT'),
                     ('TxtDcBest', 'BEST'), ('TxtDcNone', '--'),
                     ('TxtDcHelp1', 'FIND THE 4-SYMBOL'), ('TxtDcHelp2', 'CODE IN 10 TRIES.'),
                     ('TxtDcHelp3', 'SOLID: RIGHT PLACE'), ('TxtDcHelp4', 'HOLLOW: WRONG PLACE'),
                     ('TxtDcSel', 'A:START  B:MENU'),
                     ('TxtDcKeys1', 'LEFT RIGHT: SLOT'), ('TxtDcKeys2', 'UP DOWN: SYMBOL'),
                     ('TxtDcKeys3', 'A: SEND  B: CLEAR'),
                     ('TxtDcTry', 'TRY '), ('TxtDcWon', 'CODE BROKEN!        '),
                     ('TxtDcLost', 'CODE WAS:           '), ('TxtDcEnd', 'A:AGAIN  B:BACK     '),
                     ('TxtDcPause1', 'PAUSED  A:RESUME    '), ('TxtDcPause2', 'SEL:NEW B:QUIT      '),
                     ('TxtDcBroken', 'BROKEN '), ('TxtDcBlank', '                    '),
                     ('TxtDcInTries', ' TRIES')):
        lines += [f'{label}:', f'    db "{s}", 0']
    return {'lines': lines}
