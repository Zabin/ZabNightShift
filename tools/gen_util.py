"""Small helpers shared by build.py and the game generators."""


def db_lines(data, per=16):
    data = [b & 0xFF for b in data]
    return ['    db ' + ', '.join(f'${b:02X}' for b in data[i:i + per]) for i in range(0, len(data), per)]


def dw_lines(words, per=8):
    return ['    dw ' + ', '.join(f'${w:04X}' for w in words[i:i + per]) for i in range(0, len(words), per)]


def tiles_blob(label, tiles):
    out = [f'{label}:']
    for t in tiles:
        out += db_lines(t)
    return out + [f'{label}End:']


def note_freq(semi):
    hz = 130.8128 * 2 ** (semi / 12)
    return round(2048 - 131072 / hz)


def pal_words(p):
    return list(p) + [0] * (4 - len(p))


