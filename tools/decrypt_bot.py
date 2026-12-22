"""decrypt_bot.py - a Decrypt player: keeps every code that fits the marks so
far (read from the marks shown) and tries one of them."""
import itertools
import random


def marks(code, guess):
    exact = sum(a == b for a, b in zip(code, guess))
    common = sum(min(code.count(s), guess.count(s)) for s in range(1, 7))
    return exact, common - exact


def play(g, rng=None, think=3):
    rng = rng or random.Random(1)
    hard = g['wDcHard']
    cands = [c for c in itertools.product(range(1, 7), repeat=4) if hard or len(set(c)) == 4]
    tries = 0
    while not g['wDcEnd']:
        row = g['wDcRow']
        guess = rng.choice(cands) if tries else ((1, 1, 2, 2) if hard else (1, 2, 3, 4))
        if guess not in cands and tries:
            guess = cands[0]
        for slot, sym in enumerate(guess):
            while g['wDcSlot'] != slot:
                g.press('right', 2, 2)
                g.tick(think)
            for _ in range(14):
                cur = g.at('wDcGuess', row * 4 + slot)
                if cur == sym:
                    break
                up = (sym - cur) % 6 if cur else sym
                down = (cur - sym) % 6 if cur else 7 - sym
                g.press('up' if up <= down else 'down', 2, 2)
                g.tick(think)
        g.press('a', 2, 3)
        tries += 1
        # read the marks back from the peg tile on screen
        if g['wDcEnd'] == 1:
            break
        t = g.m[g.SYMS['wMapT'] + (3 + row) * 32 + 14] - g.SYMS['DC_T_PEG']
        e, p = divmod(t, 5)
        cands = [c for c in cands if marks(c, guess) == (e, p)]
        if not cands and not g['wDcEnd']:
            return None, tries
    return ('won' if g['wDcEnd'] == 1 else 'lost'), tries
