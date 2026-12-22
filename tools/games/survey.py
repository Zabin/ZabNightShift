"""Sky Survey: picture-logic puzzles (nonograms) whose answers are pictures.

The game code is src/games/survey.asm (one bank); the puzzles go in the data
banks after it. Every puzzle is checked by tools/nonogram.py first: the build
stops if line logic alone can't solve one.
"""
import os
import sys

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)

import art        # noqa: E402
import nonogram   # noqa: E402
import puzzles    # noqa: E402
from gen_util import db_lines, dw_lines, tiles_blob  # noqa: E402

LABEL = 'Survey'
ASM = 'src/games/survey.asm'

# record layout (copied to RAM when a puzzle opens)
OFF = dict(W=0, H=1, GX=2, GY=3, RPX=4, CPY=5, PVS=6, PVOX=7, PVOY=8, PACK=9, IDX=10,
           NAME=16, PAL=33, ROWN=41, ROWC=53, COLN=125, COLC=137, COLS=209)
SIZE = 353
MAXN = 6

# tiles (VRAM bank 0)
T = dict(BLANK=0, PANEL=1, CELL=2, REV=50, CLUE=54, CUR=67, PREV=71, THUMB=96)

PAPER = (29, 29, 27)
GRID_PAL = [PAPER, (21, 22, 24), (9, 10, 14), (3, 4, 9)]
GRID_HI = [(24, 27, 31), (18, 21, 27), (9, 10, 14), (3, 4, 9)]
CLUE_PAL = [(9, 11, 19), (13, 15, 23), (9, 11, 19), (30, 30, 31)]
CLUE_HI = [(6, 11, 25), (10, 15, 28), (6, 11, 25), (31, 28, 10)]
CLUE_DONE = [(9, 11, 19), (13, 15, 23), (9, 11, 19), (15, 17, 24)]
BOX = [(7, 9, 15), (7, 9, 15), (7, 9, 15), (24, 25, 29)]
BOX_SEL = [(12, 15, 26), (12, 15, 26), (12, 15, 26), (31, 31, 31)]
THUMB = [(24, 25, 28), (18, 19, 24), (10, 11, 17), (2, 3, 8)]
THUMB_SEL = [(31, 30, 24), (22, 22, 24), (12, 12, 18), (2, 3, 8)]
CURSOR = [(0, 0, 0), (31, 20, 4), (31, 26, 8), (31, 12, 2)]


def P(cols):
    return [art.rgb(*c) for c in cols]


def cell_tile(state, v):
    """state 0 empty, 1 filled, 2 X; v bits: 1 thick left, 2 thick top, 4 right edge, 8 bottom edge."""
    px = [[0] * 8 for _ in range(8)]
    if state == 1:
        for y in range(8):
            for x in range(8):
                px[y][x] = 3
    for y in range(8):
        px[y][0] = 2 if v & 1 else 1
    for x in range(8):
        px[0][x] = 2 if v & 2 else 1
    if v & 4:
        for y in range(8):
            px[y][7] = 2
    if v & 8:
        for x in range(8):
            px[7][x] = 2
    if state == 2:
        for k in range(2, 6):
            px[k][k] = 2
            px[k][7 - k] = 2
    return art.tile8(px)


SMALL = {  # 4-wide digits for 10-12
    '0': ['0110', '1001', '1001', '1001', '1001', '1001', '0110'],
    '1': ['0010', '0110', '0010', '0010', '0010', '0010', '0111'],
    '2': ['0110', '1001', '0001', '0010', '0100', '1000', '1111'],
}
ONE = ['01', '11', '01', '01', '01', '01', '01']


def clue_tile(n):
    """A clue number on the panel, with a faint ruling on its left edge so
    numbers in neighbouring tiles never run together."""
    px = [[1] + [0] * 7 for _ in range(8)]
    if n < 0:
        pass
    elif n < 10:
        g = art.glyph(str(n))
        for y in range(7):
            for x in range(5):
                if g[y][x]:
                    px[y][2 + x] = 3
    else:
        for y in range(7):
            for x in range(2):
                if ONE[y][x] == '1':
                    px[y][1 + x] = 3
            for x in range(4):
                if SMALL[str(n - 10)][y][x] == '1':
                    px[y][4 + x] = 3
    return art.tile8(px)


def corner_tile():
    px = [[0] * 8 for _ in range(8)]
    for k in range(4):
        px[0][k] = 3
        px[1][k] = 2 if k else 3
        px[k][0] = 3
        px[k][1] = 2 if k else 3
    px[1][1] = 1
    return art.tile8(px)


def thumb(p):
    s = 2 if p.w <= 6 else 1
    ox, oy = (16 - p.w * s) // 2, (16 - p.h * s) // 2
    px = [[0] * 16 for _ in range(16)]
    for y in range(p.h):
        for x in range(p.w):
            c = p.colours[y][x]
            for dy in range(s):
                for dx in range(s):
                    px[oy + y * s + dy][ox + x * s + dx] = c
    return [art.tile8(px, x, y) for y in (0, 8) for x in (0, 8)]


def record(p, pack, idx):
    rows, cols = nonogram.clues(p.solution)
    W, H = p.w, p.h
    maxn = (max(W, H) + 1) // 2
    gx, gy = 8 + (12 - W) // 2, 6 + (12 - H) // 2
    pvs = 2 if W > 6 else 4
    rec = [0] * SIZE
    vals = dict(W=W, H=H, GX=gx, GY=gy, RPX=max(0, gx - maxn - 1), CPY=max(0, gy - maxn - 1),
                PVS=pvs, PVOX=(24 - W * pvs) // 2, PVOY=(24 - H * pvs) // 2, PACK=pack, IDX=idx)
    for k, v in vals.items():
        rec[OFF[k]] = v
    for i, ch in enumerate(p.name):
        rec[OFF['NAME'] + i] = ord(ch)
    words = P(p.pal)
    for i, w in enumerate(words):
        rec[OFF['PAL'] + i * 2] = w & 0xFF
        rec[OFF['PAL'] + i * 2 + 1] = w >> 8
    for y, cl in enumerate(rows):
        cl = [c for c in cl if c]
        assert len(cl) <= MAXN
        rec[OFF['ROWN'] + y] = len(cl)
        for i, c in enumerate(cl):
            rec[OFF['ROWC'] + y * MAXN + i] = c
    for x, cl in enumerate(cols):
        cl = [c for c in cl if c]
        rec[OFF['COLN'] + x] = len(cl)
        for i, c in enumerate(cl):
            rec[OFF['COLC'] + x * MAXN + i] = c
    for y in range(H):
        for x in range(W):
            rec[OFF['COLS'] + y * W + x] = p.colours[y][x]
    return rec


def build(defs):
    bad = []
    for i, p in enumerate(puzzles.PUZZLES):
        ok, unique, _, _ = nonogram.check(p.solution)
        if not (ok and unique):
            bad.append(p.name)
    if bad:
        raise SystemExit(f'Sky Survey: not line-solvable: {", ".join(bad)}')
    for k, v in OFF.items():
        defs[f'PZ_{k}'] = v
    defs['PZ_SIZE'] = SIZE
    defs['PZ_MAXN'] = MAXN
    for k, v in T.items():
        defs[f'SV_T_{k}'] = v
    defs['NUM_PUZ'] = len(puzzles.PUZZLES)
    defs['NUM_PACKS'] = len(puzzles.PACKS)

    # tiles
    tiles = [[0] * 16, clue_tile(-1)]
    for state in range(3):
        for v in range(16):
            tiles.append(cell_tile(state, v))
    for c in range(4):
        tiles.append(art.tile8([[c] * 8 for _ in range(8)]))
    for n in range(13):
        tiles.append(clue_tile(n))
    tiles.append(corner_tile())
    assert len(tiles) == T['CUR'] + 1, len(tiles)
    lines = tiles_blob('SvTiles', tiles)
    lines += ['SvPlayPals:'] + dw_lines(art.DESK + P(GRID_PAL) + P(GRID_HI) + P(CLUE_PAL) +
                                         P(CLUE_HI) + P(CLUE_DONE) + art.DESK + art.AMBER)
    lines += ['SvSelPals:'] + dw_lines(art.DESK + art.AMBER + art.DIM + P(BOX) + P(THUMB) +
                                        P(BOX_SEL) + P(THUMB_SEL) + art.DESK)
    lines += ['SvObjPal:'] + dw_lines(P(CURSOR))

    # packs: first, count, size; name
    lines += ['SvPacks:']
    first = 0
    for k, (name, pk) in enumerate(puzzles.PACKS):
        lines += [f'    db {first}, {len(pk)}, {pk[0].w}', f'    dw TxtPack{k}']
        first += len(pk)
    for k, (name, pk) in enumerate(puzzles.PACKS):
        lines += [f'TxtPack{k}:', f'    db "{name}", 0']
    lines += ['SvPuzTable:'] + [f'    db BANK(Puz{i})\n    dw Puz{i}' for i in range(len(puzzles.PUZZLES))]
    lines += ['SvThumbTable:'] + [f'    db BANK(Thumb{i})\n    dw Thumb{i}' for i in range(len(puzzles.PUZZLES))]
    for label, s in (('TxtSky', 'SKY SURVEY'), ('TxtNo', 'NO.'), ('TxtTime', 'TIME'),
                     ('TxtBest', 'BEST '), ('TxtSaved', 'SAVED'), ('TxtNew', 'NOT SOLVED'),
                     ('TxtSelFoot', 'SEL:PACK A:GO B:MENU'), ('TxtUnknown', '?????'),
                     ('TxtPaused', 'PAUSED'), ('TxtResume', 'RESUME'), ('TxtRestart', 'RESTART'),
                     ('TxtClearX', 'CLEAR X'), ('TxtQuit', 'QUIT'), ('TxtSolved', 'SOLVED'),
                     ('TxtNewBest', 'NEW BEST'), ('TxtNext', 'A:NEXT'), ('TxtList', 'B:LIST'),
                     ('TxtSolvedN', 'SOLVED '), ('TxtBlank8', '        '),
                     ('TxtBlank20', '                    ')):
        lines += [f'{label}:', f'    db "{s}", 0']

    # data banks: records, then thumbnails
    data, cur, used = [], [], 0
    idx = 0
    for k, (name, pk) in enumerate(puzzles.PACKS):
        for j, p in enumerate(pk):
            if used + SIZE > 16000:
                data.append(cur)
                cur, used = [], 0
            cur += [f'Puz{idx}:'] + db_lines(record(p, k, j))
            used += SIZE
            idx += 1
    if used + 64 * idx > 16000:
        data.append(cur)
        cur, used = [], 0
    cur += ['ALIGN 16']
    for i, p in enumerate(puzzles.PUZZLES):
        cur += tiles_blob(f'Thumb{i}', thumb(p))
    data.append(cur)
    return {'lines': lines, 'data': data}
