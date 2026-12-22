"""Hangar: push every spare-parts crate onto a loading pad. The loader
walks the floor and pushes one crate at a time; it can't pull. B undoes.
Three packs of 10 levels (tools/hangar.py makes them; each level's par is
the proven fewest pushes). Cells are 2x2 tiles."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import art   # noqa: E402
import hangar as hg   # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402
from games.relay import quads  # noqa: E402

LABEL = 'Hangar'
ASM = 'src/games/hangar.asm'
STRIDE = 96


def grid(rows):
    return [[int(ch) if ch.isdigit() else 0 for ch in r] for r in rows]


WALL = grid([
    '2222222222222221',
    '2333333333333321',
    '2311111111111121',
    '2313111111111321',
    '2311111111111121',
    '2311111111111121',
    '2311111111111121',
    '2311111111111121',
    '2311111111111121',
    '2311111111111121',
    '2311111111111121',
    '2311111111111121',
    '2313111111111321',
    '2311111111111121',
    '2322222222222221',
    '1111111111111111'])


def floor_px(pad=False):
    px = [[0] * 16 for _ in range(16)]
    for k in range(16):
        px[15][k] = 1
        px[k][15] = 1
    if pad:
        for k in range(3, 13):
            for t in (3, 12):
                px[t][k] = 2
                px[k][t] = 2
        for k in range(5, 11):
            px[7][k] = px[8][k] = 2
    return px


CRATE = grid([
    '................',
    '.11111111111111.',
    '.13333333333331.',
    '.13222222222231.',
    '.13232222222331.',
    '.13223222223231.',
    '.13222322232231.',
    '.13222232322231.',
    '.13222223222231.',
    '.13222232322231.',
    '.13222322232231.',
    '.13223222223231.',
    '.13232222222331.',
    '.13333333333331.',
    '.11111111111111.',
    '................'])

LOADER = grid([
    '................',
    '.....333333.....',
    '....33333333....',
    '....32222223....',
    '....32111123....',
    '....33333333....',
    '.....222222.....',
    '...2222222222...',
    '..222.2222.222..',
    '..22..2222..22..',
    '..33..2222..33..',
    '......2222......',
    '.....22..22.....',
    '.....22..22.....',
    '....333..333....',
    '................'])


def loader_px(pad=False):
    px = floor_px(pad)
    for y in range(16):
        for x in range(16):
            if LOADER[y][x]:
                px[y][x] = LOADER[y][x]
    if pad:     # pad marks under the loader in colour 1 (amber in its palette)
        for y in range(16):
            for x in range(16):
                if px[y][x] == 2 and not LOADER[y][x]:
                    px[y][x] = 1
    return px


def build(defs):
    tiles = [[0] * 16]
    tiles += [[0] * 16] * 3
    defs['HG_T_VOID'] = 0
    defs['HG_T_WALL'] = len(tiles)
    tiles += quads(WALL)
    defs['HG_T_FLOOR'] = len(tiles)
    tiles += quads(floor_px())
    defs['HG_T_PAD'] = len(tiles)
    tiles += quads(floor_px(pad=True))
    defs['HG_T_CRATE'] = len(tiles)
    tiles += quads(CRATE)
    defs['HG_T_LOADER'] = len(tiles)
    tiles += quads(loader_px())
    defs['HG_T_LOADPAD'] = len(tiles)
    tiles += quads(loader_px(pad=True))
    lines = tiles_blob('HgTiles', tiles)
    nv = art.NAVY
    floor = (4, 5, 10)

    def p(*cols):
        return [art.rgb(*c) for c in cols]
    pals = (p(nv, (6, 7, 11), (12, 13, 18), (18, 19, 24)) +           # 0 walls
            p(floor, (7, 8, 14), (28, 20, 4), (31, 26, 8)) +          # 1 floor and pads
            p(floor, (12, 7, 3), (22, 14, 6), (28, 20, 10)) +         # 2 a crate
            p(floor, (6, 14, 8), (12, 24, 12), (24, 31, 20)) +        # 3 a crate on a pad
            p(floor, (28, 20, 4), (31, 18, 4), (26, 28, 31)) +        # 4 the loader
            art.DESK + art.DIM + art.AMBER)
    lines += ['HgPals:'] + dw_lines(pals)
    lines += ['HgObjPal:'] + dw_lines([art.rgb(*c) for c in ((0, 0, 0), (31, 20, 4), (31, 26, 8), (31, 31, 31))])
    packs = hg.load()
    lines += ['HgPacks:']
    first = 0
    for i, pk in enumerate(packs):
        lines += [f'    db {first}, {len(pk["levels"])}, 0', f'    dw TxtHgPack{i}']
        first += len(pk['levels'])
    defs['HG_PACKS'] = len(packs)
    defs['HG_LEVELS'] = first
    for i, pk in enumerate(packs):
        lines += [f'TxtHgPack{i}:', f'    db "{pk["name"]}", 0']
    # every level: STRIDE bytes: width, height, par, crates, loader column,
    # loader row, then the cells: 0 floor, 1 wall, 2 pad, 3 outside; +4 a crate
    lines += ['HgData:']
    for pk in packs:
        for lv in pk['levels']:
            w, h = lv['w'], max(y for y, x in lv['floor']) + 2
            floor = {tuple(c) for c in lv['floor']}
            pads = {tuple(c) for c in lv['pads']}
            crates = {tuple(c) for c in lv['crates']}
            # walls are the cells beside the floor; the rest is outside
            cells = []
            for y in range(h):
                for x in range(w):
                    if (y, x) in floor:
                        v = 2 if (y, x) in pads else 0
                        v |= 4 if (y, x) in crates else 0
                    elif any((y + dy, x + dx) in floor for dy in (-1, 0, 1) for dx in (-1, 0, 1)):
                        v = 1
                    else:
                        v = 3
                    cells.append(v)
            rec = [w, h, lv['par'], len(crates), lv['player'][1], lv['player'][0]] + cells
            assert len(rec) <= STRIDE and h <= 8
            lines += db_lines(rec + [0] * (STRIDE - len(rec)))
    for label, s in (('TxtHgTitle', 'HANGAR'), ('TxtHgCleared', 'CLEARED '), ('TxtHgOf', '/30'),
                     ('TxtHgPar', 'PAR'), ('TxtHgBest', 'BEST'), ('TxtHgPushes', ' PUSHES'),
                     ('TxtHgNotYet', 'NOT CLEARED         '), ('TxtHgListFoot', 'SEL:PACK A:GO B:MENU'),
                     ('TxtHgMoves', 'MOVES'), ('TxtHgPush', 'PUSHES'),
                     ('TxtHgPause1', 'PAUSED  A:RESUME    '), ('TxtHgPause2', 'SEL:RESET B:QUIT    '),
                     ('TxtHgUndo', 'B UNDOES A MOVE'),
                     ('TxtHgDone1', 'ALL CRATES LOADED   '), ('TxtHgDone2', 'A:NEXT  B:LIST      '),
                     ('TxtHgParHit', 'PAR!'), ('TxtHgNewBest', 'BEST!'), ('TxtHgBlank', '                    ')):
        lines += [f'{label}:', f'    db "{s}", 0']
    return {'lines': lines}
