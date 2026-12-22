"""patience_bot.py - a Night Patience player that reads the table off the
screen.

It reads the deal from the card tiles, finds a winning line with the solver
in tools/patience.py, then plays it with the cursor and A, checking after
every move that the table on screen is the one the rules say it should be
(the cartridge's moves and its sending cards up must match the solver's).
A fidgety player also picks cards up and drops them with B, and makes a
move it then takes back with Select.
"""
import random

import patience as pt
import survey_bot

COL_X = [2 + 2 * c for c in range(8)]


def read_screen(g):
    """(columns, racks, stacks): columns as lists of cards from the top (a
    column too long to show starts with None for its hidden cards), racks as
    cards or None, stacks as counts."""
    d = survey_bot.defs()
    base = g.SYMS['wMapT']

    def tile(x, y):
        return g.m[base + y * 32 + x]

    def card(x, y):
        t, s = tile(x, y), tile(x + 1, y)
        r0, s0 = t - d['PT_T_RANK'], s - d['PT_T_SUIT']
        if 0 <= r0 < 13 and 0 <= s0 < 4:
            return r0 * 4 + s0
        return None

    cols = []
    for x in COL_X:
        col = []
        for y in range(4, 18):
            if y == 4 and tile(x, y) == d['PT_T_MORE']:
                col.append(None)
                continue
            c = card(x, y)
            if c is None:
                break
            col.append(c)
        cols.append(col)
    racks = [card(2 + 2 * i, 1) for i in range(4)]
    stacks = []
    for s in range(4):
        c = card(10 + 2 * s, 1)
        stacks.append(0 if c is None else c // 4 + 1)
    return cols, racks, stacks


def settled(g, limit=30):
    """The table once it stays the same for two frames running: redrawing
    it can take the game more than one frame, and the emulator can stop in
    the middle of that."""
    a = read_screen(g)
    for _ in range(limit):
        g.tick()
        b = read_screen(g)
        if a == b:
            return b
        a = b
    return a


def visible(st):
    """What the screen shows of a solver state."""
    cols = []
    for col in st.cols:
        cols.append([None] + col[-12:] if len(col) > 13 else list(col))
    return cols, list(st.cells), list(st.found)


def goto(g, cy, cx, think=1):
    for _ in range(12):
        if g['wPtCY'] == cy:
            break
        g.press('up' if cy == 0 else 'down', 2, 2)
        g.tick(think)
    for _ in range(12):
        x = g['wPtCX']
        if x == cx:
            break
        right = (cx - x) % 8
        g.press('right' if right <= 4 else 'left', 2, 2)
        g.tick(think)


def place(where, card=None):
    """The cursor position (row, column) of a place: 0-7 columns, 8-11
    racks, 12 the stack of the card's suit."""
    if where < 8:
        return 1, where
    if where < 12:
        return 0, where - 8
    return 0, 4 + card % 4


def play_move(g, st, mv, think=1):
    src, dst = mv
    card = st.cells[src - 8] if src >= 8 else st.cols[src][-1]
    goto(g, *place(src), think)
    g.press('a', 2, 2)
    g.tick(think)
    goto(g, *place(dst, card), think)
    g.press('a', 2, 2)
    g.tick(think + 2)


def start_state(g):
    cols, racks, stacks = settled(g)
    st = pt.State(cols, racks, stacks)
    return st


def solve(g, think=1, fidget=0.0, rng=None, budget=60000):
    """Win the deal on the table. Returns the number of moves made, None if
    the solver found no line, or -1 if the table stopped matching the rules
    (the cartridge moved or sent up cards differently from the solver)."""
    rng = rng or random.Random(1)
    cols, racks, stacks = settled(g)
    if any(None in c for c in cols):
        return None
    st = pt.State(cols, racks, stacks)
    line = pt.solve_from(st, budget)
    if line is None:
        return None
    made = 0
    for mv in line:
        if g['wPtDone']:
            break
        if fidget and rng.random() < fidget:
            fidget_once(g, st, rng, think)
        play_move(g, st, mv, think)
        st.move(*mv)
        made += 1
        if settled(g) != visible(st):
            g.tick(10)                  # (look again once the table has surely been redrawn)
            if settled(g) != visible(st):
                g.pt_debug = {'move': mv, 'made': made, 'screen': read_screen(g), 'model': visible(st)}
                return -1
    g.tick(10)
    return made if g['wPtDone'] else None


def fidget_once(g, st, rng, think):
    """Pick a card up and drop it, or make some legal move and take it back."""
    if rng.random() < 0.5:
        c = rng.randrange(8)
        goto(g, 1, c, think)
        g.press('a', 2, 2)
        g.tick(think)
        g.press('b', 2, 2)
        g.tick(think)
        return
    moves = [m for m in st.moves() if m[1] != pt.FOUND]
    if not moves:
        return
    mv = rng.choice(moves)
    play_move(g, st, mv, think)
    g.press('select', 2, 2)
    g.tick(think + 2)
