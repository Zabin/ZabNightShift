"""Frequency Plan: fill a 6x6 grid with channels 1-6 so that no row, column
or 2x3 sector repeats a channel. Three packs (tools/channels.py makes and
proves them): DAY ROSTER, NIGHT ROSTER and EVEN BAND, where shaded cells hold
even channels.

Each cell is 2x2 tiles. A cell's tiles depend on what it holds (a channel,
or notes) and on which of its edges are sector borders, so the tiles come in
sets of 16: corner (TL, TR, BL, BR) * 4 + edge flags (bit 0 the side edge,
left or right; bit 1 the top or bottom edge; set = a thick border)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
import channels   # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402

LABEL = 'Frequency'
ASM = 'src/games/frequency.asm'

BIG = {
    1: ['..##..', '.###..', '..##..', '..##..', '..##..', '..##..', '..##..', '.####.'],
    2: ['.####.', '##..##', '....##', '...##.', '..##..', '.##...', '##....', '######'],
    3: ['.####.', '##..##', '....##', '..###.', '....##', '....##', '##..##', '.####.'],
    4: ['...##.', '..###.', '.####.', '##.##.', '##.##.', '######', '...##.', '...##.'],
    5: ['######', '##....', '#####.', '....##', '....##', '....##', '##..##', '.####.'],
    6: ['..###.', '.##...', '##....', '#####.', '##..##', '##..##', '##..##', '.####.'],
}
SMALL = {
    1: ['.#.', '##.', '.#.', '.#.', '###'],
    2: ['##.', '..#', '.#.', '#..', '###'],
    3: ['##.', '..#', '.#.', '..#', '##.'],
    4: ['#.#', '#.#', '###', '..#', '..#'],
    5: ['###', '#..', '##.', '..#', '##.'],
    6: ['.##', '#..', '###', '#.#', '###'],
}
NOTE_POS = {1: (1, 2), 2: (6, 2), 3: (11, 2), 4: (1, 9), 5: (6, 9), 6: (11, 9)}
# which two note bits each corner tile shows (bit 0, bit 1 of its combo)
CORNER_NOTES = {0: (1, 2), 1: (2, 3), 2: (4, 5), 3: (5, 6)}


def cell_px(left, top, right, bottom, digit=0, notes=()):
    """16x16 pixels: 0 background, 1 thin line, 2 thick line or note, 3 digit."""
    px = [[0] * 16 for _ in range(16)]
    for k in range(16):
        px[0][k] = 2 if top else 1
        px[k][0] = 2 if left else 1
        if right:
            px[k][15] = 2
        if bottom:
            px[15][k] = 2
    if digit:
        for y, row in enumerate(BIG[digit]):
            for x, ch in enumerate(row):
                if ch == '#':
                    px[4 + y][5 + x] = 3
    for n in notes:
        ox, oy = NOTE_POS[n]
        for y, row in enumerate(SMALL[n]):
            for x, ch in enumerate(row):
                if ch == '#':
                    px[oy + y][ox + x] = 2
    return px


def corner_tile(px, corner):
    ox, oy = (corner & 1) * 8, (corner >> 1) * 8
    return art.tile8([row[ox:ox + 8] for row in px[oy:oy + 8]])


def tile_set(digit=0, combo=0):
    """16 tiles: corner*4 + flags."""
    out = []
    for corner in range(4):
        for flags in range(4):
            side, end = bool(flags & 1), bool(flags & 2)
            left = side if corner in (0, 2) else False
            right = side if corner in (1, 3) else False
            top = end if corner in (0, 1) else False
            bottom = end if corner in (2, 3) else False
            notes = [n for b, n in enumerate(CORNER_NOTES[corner]) if combo >> b & 1]
            out.append(corner_tile(cell_px(left, top, right, bottom, digit, notes), corner))
    return out


def corner_flags():
    """For each cell (row-major) and corner: corner * 4 + flags."""
    out = []
    for r in range(6):
        for c in range(6):
            lt, rt = c % 3 == 0, c % 3 == 2
            tp, bt = r % 2 == 0, r % 2 == 1
            out += [0 * 4 + lt + 2 * tp, 1 * 4 + rt + 2 * tp, 2 * 4 + lt + 2 * bt, 3 * 4 + rt + 2 * bt]
    return out


def peers():
    out = []
    for r in range(6):
        for c in range(6):
            ps = sorted(channels.PEERS[(r, c)])
            assert len(ps) == 12
            out += [pr * 6 + pc for pr, pc in ps]
    return out


def build(defs):
    tiles = [[0] * 16]
    import games.survey as sv
    defs['FQ_T_CUR'] = len(tiles)
    tiles.append(sv.corner_tile())
    tiles += [[0] * 16] * (16 - len(tiles))
    defs['FQ_T_DIG'] = len(tiles)
    for d in range(7):
        tiles += tile_set(digit=d)
    defs['FQ_T_NOTE'] = len(tiles)
    for combo in (1, 2, 3):
        tiles += tile_set(combo=combo)
    assert len(tiles) <= 256, len(tiles)
    lines = tiles_blob('FqTiles', tiles)
    nv = art.NAVY
    bg, hl, teal = nv, (8, 12, 22), (3, 11, 12)
    thin, thick = (8, 10, 18), (16, 18, 24)
    white, amber, red = (28, 29, 31), (31, 24, 8), (31, 9, 6)

    def p(b, d):
        return [art.rgb(*b), art.rgb(*thin), art.rgb(*thick), art.rgb(*d)]
    pals = (p(bg, white) + p(bg, amber) + p(bg, red) + p(hl, white) + p(hl, amber) +
            p(teal, white) + p(teal, amber) + art.DIM)
    lines += ['FqPals:'] + dw_lines(pals)
    lines += ['FqObjPal:'] + dw_lines([art.rgb(*c) for c in ((0, 0, 0), (31, 20, 4), (31, 26, 8), (31, 31, 31))])
    lines += ['FqCorner:'] + db_lines(corner_flags())
    lines += ['FqPeers:'] + db_lines(peers())
    # the packs: first puzzle, count, kind (1 = even band), name
    packs = channels.load()
    lines += ['FqPacks:']
    first = 0
    for i, (name, kind, puz) in enumerate(packs):
        lines += [f'    db {first}, {len(puz)}, {1 if kind == "even" else 0}', f'    dw TxtFqPack{i}']
        first += len(puz)
    defs['FQ_PACKS'] = len(packs)
    defs['FQ_PUZ'] = first
    for i, (name, kind, puz) in enumerate(packs):
        lines += [f'TxtFqPack{i}:', f'    db "{name}", 0']
    # every puzzle: 36 bytes, the solution's channel, | $80 for a given
    lines += ['FqData:']
    for name, kind, puz in packs:
        for grid, sol in puz:
            lines += db_lines([sol[r][c] | (0x80 if grid[r][c] else 0) for r in range(6) for c in range(6)])
    for label, s in (('TxtFqTitle', 'FREQUENCY PLAN'), ('TxtFqFiled', 'FILED '), ('TxtFqOf', '/40'),
                     ('TxtFqPlan', 'PLAN'), ('TxtFqTime', 'TIME'), ('TxtFqPen', 'PEN'),
                     ('TxtFqBest', 'BEST'), ('TxtFqNone', '--:--'), ('TxtFqNotFiled', 'NOT FILED '),
                     ('TxtFqListFoot', 'SEL:PACK A:GO B:MENU'),
                     ('TxtFqKeys1', 'A:SET B:NOTE SEL:PEN'), ('TxtFqKeys2', 'START:PAUSE         '),
                     ('TxtFqEven', 'SHADED CELLS: EVEN'),
                     ('TxtFqPause1', 'PAUSED  A:RESUME    '), ('TxtFqPause2', 'SEL:CLEAR B:QUIT    '),
                     ('TxtFqDone1', 'PLAN FILED          '), ('TxtFqDone2', 'A:NEXT  B:LIST      '),
                     ('TxtFqNewBest', 'BEST!'), ('TxtFqBlank', '                    ')):
        lines += [f'{label}:', f'    db "{s}", 0']
    defs['FQ_SCORE_OFF'] = 0
    return {'lines': lines}
