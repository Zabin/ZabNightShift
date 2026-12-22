"""Night Patience: a solitaire of 8 columns, 4 spare racks (free cells) and 4
suit stacks. Deals are numbered 1-32000 and made on the cartridge with the
well-known public shuffle (tools/patience.py does the same in Python, with a
solver). Cards are 2 tiles wide; a covered card shows its top row only."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
from gen_util import dw_lines, tiles_blob  # noqa: E402
from games import survey as sv  # noqa: E402

LABEL = 'Patience'
ASM = 'src/games/patience.asm'

RANKS = {
    'A': ['.###.', '#...#', '#...#', '#####', '#...#', '#...#'],
    '2': ['####.', '....#', '.###.', '#....', '#....', '#####'],
    '3': ['####.', '....#', '.###.', '....#', '....#', '####.'],
    '4': ['#..#.', '#..#.', '#####', '...#.', '...#.', '...#.'],
    '5': ['#####', '#....', '####.', '....#', '....#', '####.'],
    '6': ['.###.', '#....', '####.', '#...#', '#...#', '.###.'],
    '7': ['#####', '....#', '...#.', '..#..', '..#..', '..#..'],
    '8': ['.###.', '#...#', '.###.', '#...#', '#...#', '.###.'],
    '9': ['.###.', '#...#', '#...#', '.####', '....#', '.###.'],
    'T': ['#.###', '#.#.#', '#.#.#', '#.#.#', '#.#.#', '#.###'],
    'J': ['..###', '...#.', '...#.', '...#.', '#..#.', '.##..'],
    'Q': ['.###.', '#...#', '#...#', '#.#.#', '#..#.', '.##.#'],
    'K': ['#...#', '#..#.', '###..', '#..#.', '#...#', '#...#'],
}
ORDER = 'A23456789TJQK'

SUITS = [   # clubs, diamonds, hearts, spades (the order of the deal)
    ['..###..', '..###..', '##.#.##', '#######', '##.#.##', '...#...', '..###..'],
    ['...#...', '..###..', '.#####.', '#######', '.#####.', '..###..', '...#...'],
    ['.##.##.', '#######', '#######', '.#####.', '..###..', '...#...', '.......'],
    ['...#...', '..###..', '.#####.', '#######', '#######', '...#...', '..###..'],
]


def blank8(c=1):
    return [[c] * 8 for _ in range(8)]


def rank_tile(ch):
    px = blank8()
    for k in range(8):
        px[0][k] = 2
        px[k][0] = 2
    for y, row in enumerate(RANKS[ch]):
        for x, v in enumerate(row):
            if v == '#':
                px[2 + y][1 + x] = 3
    return px


def suit_tile(s):
    px = blank8()
    for k in range(8):
        px[0][k] = 2
        px[k][7] = 2
    for y, row in enumerate(SUITS[s]):
        for x, v in enumerate(row):
            if v == '#' and 1 + y < 8:
                px[1 + y][x] = 3
    return px


def pip_tiles(s):
    """The last card's lower half: a big pip across both tiles."""
    px = [[1] * 16 for _ in range(8)]
    for k in range(16):
        px[7][k] = 2
    for k in range(8):
        px[k][0] = 2
        px[k][15] = 2
    for y, row in enumerate(SUITS[s]):
        for x, v in enumerate(row):
            if v == '#' and y < 7:
                px[y][4 + x] = 3
    return [[r[0:8] for r in px], [r[8:16] for r in px]]


def slot_tiles(suit=None):
    """An empty rack or suit stack: a dotted outline (with a faint suit)."""
    px = [[0] * 16 for _ in range(16)]
    for k in range(1, 15):
        if k % 2:
            px[1][k] = px[14][k] = px[k][1] = px[k][14] = 2
    if suit is not None:
        for y, row in enumerate(SUITS[suit]):
            for x, v in enumerate(row):
                if v == '#':
                    px[4 + y][4 + x] = 3
    return [[r[ox:ox + 8] for r in px[oy:oy + 8]] for oy in (0, 8) for ox in (0, 8)]


def more_tiles():
    """The top of a column too long to show: the edges of the hidden cards."""
    left, right = blank8(), blank8()
    for k in range(8):
        left[k][0] = 2
        right[k][7] = 2
    for y in (0, 3, 6):
        for k in range(8):
            left[y][k] = right[y][k] = 2
    return [left, right]


def build(defs):
    t8 = art.tile8
    tiles = [t8(blank8(0))]
    defs['PT_T_RANK'] = len(tiles)
    tiles += [t8(rank_tile(ch)) for ch in ORDER]
    defs['PT_T_SUIT'] = len(tiles)
    tiles += [t8(suit_tile(s)) for s in range(4)]
    defs['PT_T_PIP'] = len(tiles)          # left, right for each suit
    for s in range(4):
        tiles += [t8(p) for p in pip_tiles(s)]
    defs['PT_T_SLOT'] = len(tiles)         # TL TR BL BR
    tiles += [t8(p) for p in slot_tiles()]
    defs['PT_T_FSLOT'] = len(tiles)        # 4 tiles for each suit
    for s in range(4):
        tiles += [t8(p) for p in slot_tiles(s)]
    defs['PT_T_MORE'] = len(tiles)
    tiles += [t8(p) for p in more_tiles()]
    defs['PT_T_CUR'] = len(tiles)
    tiles.append(sv.corner_tile())
    lines = tiles_blob('PtTiles', tiles)
    nv = art.NAVY
    card, sel = (28, 28, 26), (31, 27, 14)

    def p(*cols):
        return [art.rgb(*c) for c in cols]
    pals = (p((2, 9, 7), (4, 13, 10), (8, 18, 14), (10, 22, 17)) +     # 0 the table and empty slots
            p((2, 9, 7), card, (13, 14, 17), (2, 2, 5)) +             # 1 a black card
            p((2, 9, 7), card, (13, 14, 17), (25, 3, 4)) +            # 2 a red card
            p((2, 9, 7), sel, (24, 17, 4), (2, 2, 5)) +               # 3 a black card picked up
            p((2, 9, 7), sel, (24, 17, 4), (25, 3, 4)) +              # 4 a red card picked up
            art.DESK + art.DIM + art.AMBER)
    del nv
    lines += ['PtPals:'] + dw_lines(pals)
    lines += ['PtObjPal:'] + dw_lines([art.rgb(*c) for c in ((0, 0, 0), (31, 20, 4), (31, 26, 8), (31, 31, 31))])
    for label, s in (('TxtPtTitle', 'NIGHT PATIENCE'), ('TxtPtDeal', 'DEAL'),
                     ('TxtPtWon', 'WON '), ('TxtPtOf', ' OF '),
                     ('TxtPtBest', 'BEST TIME'), ('TxtPtStreak', 'STREAK'), ('TxtPtBestStreak', 'BEST'),
                     ('TxtPtUpDown', 'UP/DOWN 1  L/R 100'), ('TxtPtRandom', 'SEL:RANDOM DEAL'),
                     ('TxtPtHelp1', 'A:PICK UP/PUT DOWN'), ('TxtPtHelp2', 'B:DROP  SEL:UNDO'),
                     ('TxtPtHelp3', 'A TWICE: SEND UP'),
                     ('TxtPtListFoot', 'A:DEAL   B:MENU     '),
                     ('TxtPtPause1', 'PAUSED  A:RESUME    '), ('TxtPtPause2', 'SEL:REDEAL B:QUIT   '),
                     ('TxtPtDone1', 'DEAL WON!           '), ('TxtPtDone2', 'A:NEXT DEAL  B:LIST '),
                     ('TxtPtNewBest', 'BEST!'), ('TxtPtNone', '--:--'),
                     ('TxtPtBlank', '                    ')):
        lines += [f'{label}:', f'    db "{s}", 0']
    return {'lines': lines}
