"""Relay Net: link relay towers so each has the number of links it shows.
Links run straight across or down, one or two side by side, never cross,
and every tower ends up in one network. Three packs (tools/relay.py makes
and proves them). Cells are 2x2 tiles."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
import relay as rl   # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402
from games.frequency import BIG  # noqa: E402

LABEL = 'Relay'
ASM = 'src/games/relay.asm'
STRIDE = 64

DIGITS = dict(BIG)
DIGITS[7] = ['######', '....##', '...##.', '..##..', '..##..', '.##...', '.##...', '.##...']
DIGITS[8] = ['.####.', '##..##', '##..##', '.####.', '##..##', '##..##', '##..##', '.####.']


def quads(px):
    """16x16 pixels as 4 tiles: TL, TR, BL, BR."""
    return [art.tile8([row[ox:ox + 8] for row in px[oy:oy + 8]]) for oy in (0, 8) for ox in (0, 8)]


def empty_px():
    px = [[0] * 16 for _ in range(16)]
    px[7][7] = px[7][8] = px[8][7] = px[8][8] = 1
    return px


def tower_px(n):
    px = [[0] * 16 for _ in range(16)]
    for y in range(16):
        for x in range(16):
            d = ((x - 7.5) ** 2 + (y - 7.5) ** 2) ** 0.5
            if d <= 7.4:
                px[y][x] = 2 if d > 6.2 else 1
    for y, row in enumerate(DIGITS[n]):
        for x, ch in enumerate(row):
            if ch == '#':
                px[4 + y][5 + x] = 3
    return px


def link_px(count, down):
    px = [[0] * 16 for _ in range(16)]
    rows = [7, 8] if count == 1 else [4, 5, 10, 11]
    for k in range(16):
        for r in rows:
            if down:
                px[k][r] = 3
            else:
                px[r][k] = 3
    return px


def build(defs):
    tiles = [[0] * 16]
    import games.survey as sv
    defs['RN_T_CUR'] = len(tiles)
    tiles.append(sv.corner_tile())
    tiles += [[0] * 16] * (4 - len(tiles))
    defs['RN_T_EMPTY'] = len(tiles)
    tiles += quads(empty_px())
    defs['RN_T_TOWER'] = len(tiles)
    for n in range(1, 9):
        tiles += quads(tower_px(n))
    defs['RN_T_LINK'] = len(tiles)
    for down in (False, True):
        for count in (1, 2):
            tiles += quads(link_px(count, down))
    lines = tiles_blob('RnTiles', tiles)
    nv = art.NAVY
    link = [art.rgb(*nv), art.rgb(8, 10, 18), art.rgb(10, 18, 28), art.rgb(14, 24, 31)]

    def tower(fill, ring, digit):
        return [art.rgb(*nv), art.rgb(*fill), art.rgb(*ring), art.rgb(*digit)]
    red_text = [art.rgb(*nv), art.rgb(10, 3, 3), art.rgb(20, 6, 5), art.rgb(31, 9, 6)]
    pals = (link + tower((6, 8, 16), (20, 22, 28), (31, 31, 31)) + art.DESK + art.DIM + art.AMBER +
            red_text + tower((4, 10, 8), (8, 20, 12), (16, 28, 18)) + tower((14, 3, 3), (31, 9, 6), (31, 31, 31)))
    lines += ['RnPals:'] + dw_lines(pals)
    lines += ['RnObjPal:'] + dw_lines([art.rgb(*c) for c in ((0, 0, 0), (31, 20, 4), (31, 26, 8), (31, 31, 31))])
    packs = rl.load()
    lines += ['RnPacks:']
    first = 0
    for i, pk in enumerate(packs):
        lines += [f'    db {first}, {len(pk["nets"])}, {pk["w"]}', f'    dw TxtRnPack{i}']
        first += len(pk['nets'])
    defs['RN_PACKS'] = len(packs)
    for i, pk in enumerate(packs):
        lines += [f'TxtRnPack{i}:', f'    db "{pk["name"]} {pk["w"]}X{pk["h"]}", 0']
    # every network: STRIDE bytes: width, height, towers, then row, column,
    # links for each tower (the first is where the cursor starts)
    lines += ['RnData:']
    for pk in packs:
        for net in pk['nets']:
            rec = [pk['w'], pk['h'], len(net['towers'])]
            for r, c, n in net['towers']:
                rec += [r, c, n]
            assert len(rec) <= STRIDE
            rec += [0] * (STRIDE - len(rec))
            lines += db_lines(rec)
    for label, s in (('TxtRnTitle', 'RELAY NET'), ('TxtRnFound', 'LINKED '), ('TxtRnOf', '/36'),
                     ('TxtRnNet', 'NET'), ('TxtRnBest', 'BEST'), ('TxtRnNone', '--:--'),
                     ('TxtRnNotYet', 'NOT LINKED'), ('TxtRnListFoot', 'SEL:PACK A:GO B:MENU'),
                     ('TxtRnKeys', 'A+DIR LINK B+DIR CUT'),
                     ('TxtRnPause1', 'PAUSED  A:RESUME    '), ('TxtRnPause2', 'SEL:CLEAR B:QUIT    '),
                     ('TxtRnDone1', 'NETWORK UP          '), ('TxtRnDone2', 'A:NEXT  B:LIST      '),
                     ('TxtRnNewBest', 'BEST!'), ('TxtRnBlank', '                    ')):
        lines += [f'{label}:', f'    db "{s}", 0']
    return {'lines': lines}
