"""Fleet Plot: find a constellation of satellites in the sky from the number
of satellite cells in each row and column and a few revealed cells.
Satellites are straight runs of 1-4 cells that never touch, not even at a
corner. Three packs (tools/fleet.py makes and proves them)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
import fleet as fl   # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402

LABEL = 'Fleet'
ASM = 'src/games/fleet.asm'
STRIDE = 128            # bytes per sky in the data


def cell_base():
    px = [[0] * 8 for _ in range(8)]
    for k in range(8):
        px[0][k] = 1
        px[k][0] = 1
    return px


def sky_px(big=False):
    px = cell_base()
    for y in range(3, 6) if big else range(4, 6):
        for x in range(3, 6) if big else range(4, 6):
            px[y][x] = 2
    return px


def sat_px(right, down, left, up, middle=False):
    """A satellite piece: a body joined to its neighbours, with a panel line."""
    px = cell_base()
    x0, x1 = (0 if left else 2), (7 if right else 6)
    y0, y1 = (0 if up else 2), (7 if down else 6)
    if middle:
        x0, x1, y0, y1 = 1, 7, 1, 7
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            px[y][x] = 3
    # round the free corners
    if not middle:
        if not (left or up):
            px[y0][x0] = 0
        if not (right or up):
            px[y0][x1] = 0
        if not (left or down):
            px[y1][x0] = 0
        if not (right or down):
            px[y1][x1] = 0
    # a dark panel line across the middle of the body
    for x in range(max(x0, 1), x1 + 1):
        if px[4][x] == 3:
            px[4][x] = 2
    return px


def build(defs):
    tiles = [[0] * 16]
    import games.survey as sv
    defs['FL_T_CUR'] = len(tiles)
    tiles.append(sv.corner_tile())
    defs['FL_T_CELL'] = len(tiles)
    tiles.append(art.tile8(cell_base()))
    defs['FL_T_SKY'] = len(tiles)
    tiles.append(art.tile8(sky_px()))
    tiles += [[0] * 16] * (8 - len(tiles))
    # player pieces by neighbour mask: bit 0 right, 1 down, 2 left, 3 up
    defs['FL_T_SAT'] = len(tiles)
    for m in range(16):
        tiles.append(art.tile8(sat_px(m & 1, m & 2, m & 4, m & 8)))
    # revealed cells by kind: sky, single, end right/down/left/up, middle
    defs['FL_T_HINT'] = len(tiles)
    tiles.append(art.tile8(sky_px(big=True)))
    tiles.append(art.tile8(sat_px(0, 0, 0, 0)))
    for m in (1, 2, 4, 8):
        tiles.append(art.tile8(sat_px(m & 1, m & 2, m & 4, m & 8)))
    tiles.append(art.tile8(sat_px(0, 0, 0, 0, middle=True)))
    lines = tiles_blob('FlTiles', tiles)
    sky, line, detail = (2, 3, 9), (7, 9, 17), (10, 14, 22)
    white, amber, red = (28, 29, 31), (31, 24, 8), (31, 9, 6)

    def p(d):
        return [art.rgb(*sky), art.rgb(*line), art.rgb(*detail), art.rgb(*d)]
    red_text = [art.rgb(*art.NAVY), art.rgb(10, 3, 3), art.rgb(20, 6, 5), art.rgb(*red)]
    pals = p(white) + p(amber) + art.DESK + art.DIM + art.AMBER + red_text + p(red) + art.DESK
    lines += ['FlPals:'] + dw_lines(pals)
    lines += ['FlObjPal:'] + dw_lines([art.rgb(*c) for c in ((0, 0, 0), (31, 20, 4), (31, 26, 8), (31, 31, 31))])
    packs = fl.load()
    lines += ['FlPacks:']
    first = 0
    for i, pk in enumerate(packs):
        lines += [f'    db {first}, {len(pk["skies"])}, {pk["size"]}', f'    dw TxtFlPack{i}']
        first += len(pk['skies'])
    defs['FL_PACKS'] = len(packs)
    defs['FL_PUZ'] = first
    for i, pk in enumerate(packs):
        lines += [f'TxtFlPack{i}:', f'    db "{pk["name"]}", 0']
    # every sky: STRIDE bytes: n, row counts (10), column counts (10), pad to
    # 28, then n*n cells: bit 0 a satellite, bits 4-6 a hint's kind + 1
    defs['FL_STRIDE'] = STRIDE
    defs['FL_ROWS'] = 1
    defs['FL_COLS'] = 11
    defs['FL_CELLS'] = 28
    lines += ['FlData:']
    for pk in packs:
        n = pk['size']
        for s in pk['skies']:
            rec = [n] + s['rows'] + [0] * (10 - n) + s['cols'] + [0] * (10 - n)
            rec += [0] * (28 - len(rec))
            hints = {(r, c): k for r, c, k in s['hints']}
            for r in range(n):
                for c in range(n):
                    v = s['grid'][r][c]
                    if (r, c) in hints:
                        v |= (hints[(r, c)] + 1) << 4
                    rec.append(v)
            rec += [0] * (STRIDE - len(rec))
            lines += db_lines(rec)
    # the fleet for each size: ships of length 4..1
    for n, fleet in fl.FLEETS.items():
        lines += [f'FlFleet{n}:'] + db_lines([fleet.count(L) for L in (4, 3, 2, 1)])
    for label, s in (('TxtFlTitle', 'FLEET PLOT'), ('TxtFlFound', 'FOUND '), ('TxtFlOf', '/36'),
                     ('TxtFlSky', 'SKY'), ('TxtFlTime', 'TIME'), ('TxtFlBest', 'BEST'),
                     ('TxtFlNone', '--:--'), ('TxtFlNotYet', 'NOT FOUND '),
                     ('TxtFlListFoot', 'SEL:PACK A:GO B:MENU'),
                     ('TxtFlKeys1', 'A:SATELLITE B:SKY   '), ('TxtFlKeys2', 'START:PAUSE         '),
                     ('TxtFlFleet', 'FLEET'),
                     ('TxtFlPause1', 'PAUSED  A:RESUME    '), ('TxtFlPause2', 'SEL:CLEAR B:QUIT    '),
                     ('TxtFlDone1', 'FLEET PLOTTED       '), ('TxtFlDone2', 'A:NEXT  B:LIST      '),
                     ('TxtFlNewBest', 'BEST!'), ('TxtFlBlank', '                    ')):
        lines += [f'{label}:', f'    db "{s}", 0']
    return {'lines': lines}
