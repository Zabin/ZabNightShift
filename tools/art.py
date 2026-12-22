"""
art.py - every picture in Night Shift, as code or text, plus the palettes.

Pixels are palette indexes 0-3 (0 is see-through for sprites).

    python3 tools/art.py preview.png      # the font, title and icons on one sheet

Video memory: VRAM bank 1 tiles 0-63 hold the 5x7 font (ASCII 32-95) on
every screen; VRAM bank 0 is each screen's own (background and sprites share
it, 8x8 sprites).
"""

import math


def rgb(r, g, b):
    return (r & 31) | (g & 31) << 5 | (b & 31) << 10


def pal(*cols):
    return [rgb(*c) for c in cols]


# ---------------------------------------------------------------- colours
NAVY = (2, 3, 8)
DESK = pal(NAVY, (6, 8, 14), (14, 16, 22), (28, 29, 31))          # text on the desk
AMBER = pal(NAVY, (10, 7, 2), (20, 14, 3), (31, 24, 8))            # amber text
DIM = pal(NAVY, (5, 6, 11), (8, 10, 16), (13, 15, 21))             # dim text


# ---------------------------------------------------------------- canvas
class Canvas:
    def __init__(self, w=16, h=16, fill=0):
        self.w, self.h = w, h
        self.p = [[fill] * w for _ in range(h)]

    def dot(self, x, y, c):
        x, y = int(round(x)), int(round(y))
        if 0 <= x < self.w and 0 <= y < self.h:
            self.p[y][x] = c

    def each(self, test, c):
        for y in range(self.h):
            for x in range(self.w):
                if test(x + 0.5, y + 0.5):
                    self.p[y][x] = c

    def disc(self, cx, cy, r, c):
        self.each(lambda x, y: (x - cx) ** 2 + (y - cy) ** 2 <= r * r, c)

    def ring(self, cx, cy, r0, r1, c):
        self.each(lambda x, y: r0 * r0 <= (x - cx) ** 2 + (y - cy) ** 2 <= r1 * r1, c)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.dot(x, y, c)

    def line(self, x0, y0, x1, y1, c):
        n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
        for i in range(n + 1):
            t = i / n
            self.dot(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, c)

    def poly(self, pts, c):
        def inside(x, y):
            hit = False
            for i in range(len(pts)):
                (ax, ay), (bx, by) = pts[i], pts[i - 1]
                if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
                    hit = not hit
            return hit
        self.each(inside, c)

    def text(self, rows, x0=0, y0=0):
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                if ch != '.':
                    self.dot(x0 + x, y0 + y, int(ch))


def grid(rows):
    return [[0 if ch == '.' else int(ch) for ch in row] for row in rows]


def px_of(pic):
    return pic.p if isinstance(pic, Canvas) else grid(pic)


def tile8(px, x0=0, y0=0):
    out = []
    for y in range(8):
        lo = hi = 0
        for x in range(8):
            v = px[y0 + y][x0 + x]
            lo |= (v & 1) << (7 - x)
            hi |= (v >> 1 & 1) << (7 - x)
        out += [lo, hi]
    return out


def bg_tiles(pic):
    """Row-major 8x8 tiles."""
    px = px_of(pic)
    h, w = len(px), len(px[0])
    return [tile8(px, x, y) for y in range(0, h, 8) for x in range(0, w, 8)]


# ---------------------------------------------------------------- font (ASCII 32-95)
FONT = {
    ' ': '00000 00000 00000 00000 00000 00000 00000',
    '!': '00100 00100 00100 00100 00100 00000 00100',
    '"': '01010 01010 00000 00000 00000 00000 00000',
    '#': '11111 11111 11111 11111 11111 11111 11111',   # a solid block
    '$': '00000 01110 11111 11111 11111 01110 00000',   # a disc
    '%': '11001 11010 00010 00100 01000 01011 10011',
    '&': '00000 01110 10001 10001 10001 01110 00000',   # a ring
    "'": '00100 00100 00000 00000 00000 00000 00000',
    '(': '00010 00100 01000 01000 01000 00100 00010',
    ')': '01000 00100 00010 00010 00010 00100 01000',
    '*': '00000 10101 01110 11111 01110 10101 00000',
    '+': '00000 00100 00100 11111 00100 00100 00000',
    ',': '00000 00000 00000 00000 00110 00100 01000',
    '-': '00000 00000 00000 11111 00000 00000 00000',
    '.': '00000 00000 00000 00000 00000 01100 01100',
    '/': '00001 00010 00010 00100 01000 01000 10000',
    '0': '01110 10001 10011 10101 11001 10001 01110', '1': '00100 01100 00100 00100 00100 00100 01110',
    '2': '01110 10001 00001 00010 00100 01000 11111', '3': '11110 00001 00001 01110 00001 00001 11110',
    '4': '00010 00110 01010 10010 11111 00010 00010', '5': '11111 10000 11110 00001 00001 10001 01110',
    '6': '00110 01000 10000 11110 10001 10001 01110', '7': '11111 00001 00010 00100 01000 01000 01000',
    '8': '01110 10001 10001 01110 10001 10001 01110', '9': '01110 10001 10001 01111 00001 00010 01100',
    ':': '00000 01100 01100 00000 01100 01100 00000',
    ';': '00000 01100 01100 00000 01100 00100 01000',
    '<': '00010 00100 01000 10000 01000 00100 00010',
    '=': '00000 00000 11111 00000 11111 00000 00000',
    '>': '01000 00100 00010 00001 00010 00100 01000',
    '?': '01110 10001 00001 00010 00100 00000 00100',
    '@': '01000 01100 01110 01111 01110 01100 01000',   # a pointer
    'A': '01110 10001 10001 11111 10001 10001 10001', 'B': '11110 10001 10001 11110 10001 10001 11110',
    'C': '01110 10001 10000 10000 10000 10001 01110', 'D': '11100 10010 10001 10001 10001 10010 11100',
    'E': '11111 10000 10000 11110 10000 10000 11111', 'F': '11111 10000 10000 11110 10000 10000 10000',
    'G': '01110 10001 10000 10111 10001 10001 01111', 'H': '10001 10001 10001 11111 10001 10001 10001',
    'I': '01110 00100 00100 00100 00100 00100 01110', 'J': '00111 00010 00010 00010 00010 10010 01100',
    'K': '10001 10010 10100 11000 10100 10010 10001', 'L': '10000 10000 10000 10000 10000 10000 11111',
    'M': '10001 11011 10101 10101 10001 10001 10001', 'N': '10001 10001 11001 10101 10011 10001 10001',
    'O': '01110 10001 10001 10001 10001 10001 01110', 'P': '11110 10001 10001 11110 10000 10000 10000',
    'Q': '01110 10001 10001 10001 10101 10010 01101', 'R': '11110 10001 10001 11110 10100 10010 10001',
    'S': '01111 10000 10000 01110 00001 00001 11110', 'T': '11111 00100 00100 00100 00100 00100 00100',
    'U': '10001 10001 10001 10001 10001 10001 01110', 'V': '10001 10001 10001 10001 10001 01010 00100',
    'W': '10001 10001 10001 10101 10101 10101 01010', 'X': '10001 10001 01010 00100 01010 10001 10001',
    'Y': '10001 10001 01010 00100 00100 00100 00100', 'Z': '11111 00001 00010 00100 01000 10000 11111',
    '[': '01110 01000 01000 01000 01000 01000 01110',
    '\\': '00000 00001 00010 10100 01000 00000 00000',  # a tick
    ']': '01110 00010 00010 00010 00010 00010 01110',
    '^': '00100 01110 10101 00100 00100 00100 00000',   # arrow up
    '_': '00000 00100 00100 00100 10101 01110 00100',   # arrow down
}
FONT['x'] = '00000 00000 10001 01010 00100 01010 10001'


def glyph(ch):
    return [[1 if b == '1' else 0 for b in r] for r in FONT[ch].split()]


def font_tiles():
    """64 tiles: ASCII 32-95, ink colour 3 on colour 0, one pixel in from the left and top."""
    out = []
    for code in range(32, 96):
        ch = chr(code)
        g = glyph(ch if ch in FONT else ' ')
        px = [[0] * 8 for _ in range(8)]
        for y in range(7):
            for x in range(5):
                if g[y][x]:
                    px[y][1 + x] = 3
        out.append(tile8(px))
    return out


def text_codes(s):
    """Tile numbers of a string in the font (lower case shows as 'x' only for 'x')."""
    return [ord(ch) - 32 for ch in s]


def big_letter(ch, c=3, shade=2):
    """A letter at twice the size: 16x16 pixels, as 4 row-major tiles, with a drop shadow."""
    g = glyph(ch)
    px = [[0] * 16 for _ in range(16)]
    for y in range(7):
        for x in range(5):
            if g[y][x]:
                for dy in range(2):
                    for dx in range(2):
                        X, Y = 3 + x * 2 + dx, 1 + y * 2 + dy
                        if px[Y + 1][X + 1] == 0:
                            px[Y + 1][X + 1] = shade
                        px[Y][X] = c
    return [tile8(px, x, y) for y in (0, 8) for x in (0, 8)]


# ---------------------------------------------------------------- title
def title_dish():
    """The station's dish on its tower, 32x40, colours 1-3 on the night sky (0)."""
    c = Canvas(32, 40)
    # the reflector: a tilted bowl
    c.each(lambda x, y: ((x - 13) * 0.8 + (y - 14) * 0.6) ** 2 / 13 ** 2 +
           ((x - 13) * -0.6 + (y - 14) * 0.8) ** 2 / 4.5 ** 2 <= 1 and
           ((x - 13) * -0.6 + (y - 14) * 0.8) >= -1.5, 2)
    c.each(lambda x, y: ((x - 13) * 0.8 + (y - 14) * 0.6) ** 2 / 12 ** 2 +
           ((x - 13) * -0.6 + (y - 14) * 0.8) ** 2 / 3 ** 2 <= 1 and
           ((x - 13) * -0.6 + (y - 14) * 0.8) < 0.5, 3)
    c.line(13, 14, 19, 6, 1)        # the feed arm
    c.disc(19.5, 5.5, 1.3, 3)
    c.rect(13, 18, 16, 33, 1)       # the pedestal
    c.rect(12, 20, 17, 21, 2)
    c.poly([(6, 40), (26, 40), (20, 33), (12, 33)], 2)   # the building
    c.rect(9, 36, 11, 37, 3)        # a lit window
    c.rect(20, 36, 22, 37, 3)
    return c


def star_tiles():
    out = []
    for pts in ([(3, 3, 3)], [(5, 2, 2), (1, 6, 1)], [(2, 4, 3), (2, 3, 1), (2, 5, 1), (1, 4, 1), (3, 4, 1)],
                [(6, 6, 1)]):
        px = [[0] * 8 for _ in range(8)]
        for x, y, c in pts:
            px[y][x] = c
        out.append(tile8(px))
    return out


def satellite_obj():
    """A small satellite sprite (8x8) that crosses the title sky."""
    return grid([
        '........',
        '11.3.11.',
        '11333111',
        '11.3.11.',
        '...2....',
        '........',
        '........',
        '........',
    ])


# ---------------------------------------------------------------- menu icons (16x16)
def icon(name):
    c = Canvas(16, 16)
    if name == 'survey':            # a picture-logic grid
        for y in range(4):
            for x in range(4):
                c.rect(1 + x * 4, 1 + y * 4, 3 + x * 4, 3 + y * 4, 1)
        for x, y in ((1, 0), (2, 0), (0, 1), (1, 1), (2, 1), (3, 1), (1, 2), (2, 2), (0, 3), (3, 3)):
            c.rect(1 + x * 4, 1 + y * 4, 3 + x * 4, 3 + y * 4, 3)
    elif name == 'sweep':           # a flag in a cell grid
        c.rect(0, 0, 15, 15, 1)
        for k in range(0, 16, 5):
            c.line(k, 0, k, 15, 2)
            c.line(0, k, 15, k, 2)
        c.rect(7, 3, 7, 12, 3)
        c.poly([(8, 3), (13, 5.5), (8, 8)], 3)
        c.rect(5, 12, 10, 13, 3)
    elif name == 'uplink':          # cables to a dish
        c.rect(1, 7, 8, 8, 2)
        c.rect(7, 2, 8, 8, 2)
        c.rect(7, 7, 14, 8, 2)
        c.disc(8, 8, 2.5, 3)
        c.disc(1.5, 7.5, 1.6, 1)
        c.disc(14.5, 7.5, 1.6, 1)
        c.disc(7.5, 1.5, 1.6, 1)
    elif name == 'decrypt':         # a padlock
        c.ring(8, 6, 3, 4.6, 2)
        c.rect(2, 7, 13, 15, 3)
        c.rect(7, 9, 8, 12, 1)
    elif name == 'spectrum':        # two discs
        c.disc(5, 6, 4.4, 3)
        c.disc(11, 10, 4.4, 1)
        c.ring(11, 10, 3.6, 4.6, 2)
    elif name == 'tracking':        # a dish and an arc
        c.each(lambda x, y: (x - 3) ** 2 + (y - 16) ** 2 <= 144 and (x - 3) ** 2 + (y - 16) ** 2 >= 120, 2)
        c.disc(12, 4, 1.6, 3)
        c.poly([(2, 15), (9, 8), (11, 15)], 1)
        c.line(5, 12, 9, 8, 3)
    elif name == 'frequency':       # a 3x3 block of channel cells, one lit
        c.rect(0, 0, 15, 15, 2)
        for k in (5, 10):
            c.line(k, 0, k, 15, 1)
            c.line(0, k, 15, k, 1)
        for x, y in ((0, 0), (1, 2), (2, 1)):
            c.rect(1 + x * 5, 1 + y * 5, 4 + x * 5, 4 + y * 5, 3)
    elif name == 'fleet':           # a satellite of 3 cells and a single one
        c.rect(0, 0, 15, 15, 1)
        c.rect(2, 3, 12, 6, 2)
        c.rect(3, 4, 11, 5, 3)
        c.disc(12.5, 11.5, 2.2, 3)
        c.rect(1, 10, 6, 13, 2)
    elif name == 'relay':           # three towers, a double and a single link
        c.rect(3, 3, 12, 3, 2)
        c.rect(3, 5, 12, 5, 2)
        c.rect(3, 4, 3, 13, 2)
        for x, y in ((3, 4), (12, 4), (3, 13)):
            c.disc(x, y, 2.6, 3)
            c.disc(x, y, 1.2, 1)
    elif name == 'hangar':          # a crate on a pad
        c.rect(0, 13, 15, 15, 1)
        c.rect(3, 4, 12, 13, 2)
        c.rect(3, 4, 12, 4, 3)
        c.rect(3, 13, 12, 13, 3)
        c.line(3, 4, 12, 13, 3)
        c.line(12, 4, 3, 13, 3)
    elif name == 'patience':        # two fanned cards
        c.rect(1, 1, 9, 13, 2)
        c.rect(6, 3, 14, 15, 3)
        c.rect(7, 4, 13, 14, 1)
        c.disc(10, 9, 2, 3)
    elif name == 'docking':         # a capsule nosing into a port
        c.rect(11, 2, 15, 13, 2)
        c.rect(10, 6, 11, 9, 3)
        c.poly([(1, 4), (7, 6), (7, 9), (1, 11)], 3)
        c.rect(7, 7, 9, 8, 1)
    return c


ICON_PALS = {
    'survey': pal(NAVY, (10, 12, 20), (20, 22, 28), (31, 24, 8)),
    'sweep': pal(NAVY, (14, 16, 22), (8, 10, 16), (31, 10, 6)),
    'uplink': pal(NAVY, (31, 24, 8), (10, 22, 31), (28, 29, 31)),
    'decrypt': pal(NAVY, (31, 30, 14), (20, 22, 26), (31, 22, 4)),
    'spectrum': pal(NAVY, (30, 30, 30), (12, 14, 20), (8, 26, 16)),
    'tracking': pal(NAVY, (20, 22, 28), (10, 14, 24), (31, 24, 8)),
    'frequency': pal(NAVY, (8, 10, 18), (16, 18, 24), (10, 24, 31)),
    'fleet': pal(NAVY, (6, 8, 16), (16, 18, 24), (31, 24, 8)),
    'relay': pal(NAVY, (20, 22, 28), (14, 24, 31), (31, 24, 8)),
    'hangar': pal(NAVY, (10, 12, 18), (24, 16, 6), (31, 26, 12)),
    'patience': pal(NAVY, (24, 6, 6), (20, 22, 28), (31, 31, 31)),
    'docking': pal(NAVY, (31, 24, 8), (18, 20, 26), (28, 29, 31)),
}


if __name__ == '__main__':
    import sys
    from PIL import Image
    sheet = Image.new("RGB", (300, 128), (0, 0, 0))
    cols = [(10, 12, 30), (80, 90, 120), (150, 160, 190), (240, 240, 250)]

    def put(px, ox, oy, s=2):
        for y, r in enumerate(px):
            for x, v in enumerate(r):
                for dy in range(s):
                    for dx in range(s):
                        sheet.putpixel((ox + x * s + dx, oy + y * s + dy), cols[v])
    put(title_dish().p, 0, 0)
    for i, n in enumerate(ICON_PALS):
        put(icon(n).p, 70 + i * 34, 0)
    sheet.save(sys.argv[1] if len(sys.argv) > 1 else 'art.png')
