"""sheet.py - draws every Sky Survey puzzle (solution in colour) on one PNG,
marked BAD where line logic can't finish it.

    python3 tools/sheet.py out.png [pack]
"""
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, __file__.rsplit('/', 1)[0])
import nonogram  # noqa: E402
import puzzles   # noqa: E402


def draw(ps, path, scale=8):
    cols = 6
    cell = 12 * scale + 24
    rows = (len(ps) + cols - 1) // cols
    im = Image.new('RGB', (cols * cell, rows * (cell + 12)), (60, 60, 60))
    d = ImageDraw.Draw(im)
    for i, p in enumerate(ps):
        ox, oy = (i % cols) * cell + 8, (i // cols) * (cell + 12) + 8
        pal = [tuple(v * 255 // 31 for v in c) for c in p.pal]
        for y in range(p.h):
            for x in range(p.w):
                c = pal[p.colours[y][x]]
                d.rectangle([ox + x * scale, oy + y * scale, ox + x * scale + scale - 1,
                             oy + y * scale + scale - 1], fill=c)
        ok, unique, passes, left = nonogram.check(p.solution)
        tag = '' if ok and unique else ' BAD'
        d.text((ox, oy + p.h * scale + 2), f'{p.name[:14]}{tag}', fill=(255, 80, 80) if tag else (255, 255, 255))
    im.save(path)


if __name__ == '__main__':
    pk = sys.argv[2] if len(sys.argv) > 2 else None
    ps = puzzles.PUZZLES if pk is None else dict(puzzles.PACKS)[pk]
    draw(ps, sys.argv[1])
