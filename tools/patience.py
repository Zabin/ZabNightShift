"""patience.py - Night Patience: deals, rules, and a solver that plays by the
game's own moves.

A deal is numbered 1-9999 and dealt with the well-known public card shuffle
for this kind of patience (a linear congruential generator), so the same
number always gives the same 8 columns. Every deal from 1 to 32000 but one
(11982, outside the range offered) is known to be winnable; check() plays
a sample with the solver here as a cross-check.

Cards: rank 1-13, suit 0 clubs, 1 diamonds, 2 hearts, 3 spades; a card is
rank * 4 + suit - 4 (0-51). Red: diamonds and hearts.

A move is (source, target): sources and targets are the 8 columns (0-7) and
4 free cells (8-11); targets also include the foundations (12). As in the
game, a move to a column takes the run of cards that fits it (or, onto an
empty column, the longest run it can), as many as the free cells and empty
columns allow; after every move, cards that are safe to play go up to the
foundations by themselves.
"""
import heapq
import itertools

FOUND = 12


def rank(c):
    return c // 4 + 1


def suit(c):
    return c % 4


def red(c):
    return suit(c) in (1, 2)


def deal(n):
    seed = n
    deck = list(range(52))
    cols = [[] for _ in range(8)]
    for i in range(52):
        seed = (seed * 214013 + 2531011) & 0x7FFFFFFF
        r = seed >> 16
        left = 52 - i
        j = r % left
        cols[i % 8].append(deck[j])
        deck[j] = deck[left - 1]
    return cols


class State:
    __slots__ = ('cols', 'cells', 'found')

    def __init__(self, cols, cells=None, found=None):
        self.cols = [list(c) for c in cols]
        self.cells = list(cells) if cells else [None] * 4
        self.found = list(found) if found else [0] * 4

    def copy(self):
        return State(self.cols, self.cells, self.found)

    def key(self):
        return (tuple(sorted(tuple(c) for c in self.cols)), tuple(sorted(c for c in self.cells if c is not None)),
                tuple(self.found))

    def won(self):
        return sum(self.found) == 52

    def limit(self, to_empty=False):
        free = self.cells.count(None)
        empty = sum(1 for c in self.cols if not c) - (1 if to_empty else 0)
        return (free + 1) * (2 ** max(0, empty))

    def run_len(self, col):
        """Length of the ordered run at the end of a column."""
        c = self.cols[col]
        n = 1 if c else 0
        while n < len(c):
            a, b = c[-n - 1], c[-n]
            if rank(a) == rank(b) + 1 and red(a) != red(b):
                n += 1
            else:
                break
        return n

    def count_for(self, src, dst):
        """Cards a move from src to dst takes (0 = not a legal move)."""
        if src == dst:
            return 0
        if src >= 8:
            card = self.cells[src - 8]
            if card is None:
                return 0
            if dst == FOUND:
                return 1 if self.found[suit(card)] == rank(card) - 1 else 0
            if dst >= 8:
                return 1 if self.cells[dst - 8] is None else 0
            col = self.cols[dst]
            if not col:
                return 1
            t = col[-1]
            return 1 if rank(t) == rank(card) + 1 and red(t) != red(card) else 0
        col = self.cols[src]
        if not col:
            return 0
        if dst == FOUND:
            card = col[-1]
            return 1 if self.found[suit(card)] == rank(card) - 1 else 0
        if dst >= 8:
            return 1 if self.cells[dst - 8] is None else 0
        run = self.run_len(src)
        target = self.cols[dst]
        if not target:
            n = min(run, self.limit(to_empty=True))
            return n if n < len(col) or n > 0 else 0
        t = target[-1]
        for n in range(1, run + 1):
            b = col[-n]
            if rank(t) == rank(b) + 1 and red(t) != red(b):
                return n if n <= self.limit() else 0
        return 0

    def move(self, src, dst):
        n = self.count_for(src, dst)
        if not n:
            return False
        if src >= 8:
            cards = [self.cells[src - 8]]
            self.cells[src - 8] = None
        else:
            cards = self.cols[src][-n:]
            del self.cols[src][-n:]
        if dst == FOUND:
            self.found[suit(cards[0])] += 1
        elif dst >= 8:
            self.cells[dst - 8] = cards[0]
        else:
            self.cols[dst] += cards
        self.auto()
        return True

    def safe(self, card):
        r = rank(card)
        if self.found[suit(card)] != r - 1:
            return False
        if r <= 2:
            return True
        opp = [self.found[s] for s in range(4) if (s in (1, 2)) != red(card)]
        return min(opp) >= r - 1

    def auto(self):
        moved = True
        while moved:
            moved = False
            for i, card in enumerate(self.cells):
                if card is not None and self.safe(card):
                    self.found[suit(card)] += 1
                    self.cells[i] = None
                    moved = True
            for col in self.cols:
                if col and self.safe(col[-1]):
                    self.found[suit(col[-1])] += 1
                    col.pop()
                    moved = True

    def moves(self):
        out = []
        free = [8 + self.cells.index(None)] if None in self.cells else []
        for src in range(12):
            for dst in list(range(8)) + [FOUND] + free:
                if dst >= 8 and dst != FOUND and src >= 8:
                    continue
                if self.count_for(src, dst):
                    out.append((src, dst))
        return out

    def score(self):
        """Lower is better: cards still out, and cards buried above low ones."""
        s = (52 - sum(self.found)) * 10
        for col in self.cols:
            for i, c in enumerate(col):
                if rank(c) <= self.found[suit(c)] + 3:
                    s += (len(col) - i - 1) * 2
        s += sum(1 for c in self.cells if c is not None) * 3
        s -= sum(1 for c in self.cols if not c) * 4
        return s


def solve(cols, budget=60000):
    """A list of moves that wins from a fresh deal, or None."""
    start = State(cols)
    start.auto()
    return solve_from(start, budget)


def solve_from(start, budget=60000):
    """A list of moves that wins from this state, or None (best-first search)."""
    seen = {start.key()}
    tie = itertools.count()
    heap = [(start.score(), next(tie), start, [])]
    while heap and budget:
        budget -= 1
        _, _, st, path = heapq.heappop(heap)
        if st.won():
            return path
        for mv in st.moves():
            ns = st.copy()
            ns.move(*mv)
            k = ns.key()
            if k in seen:
                continue
            seen.add(k)
            heapq.heappush(heap, (ns.score() + len(path) // 8, next(tie), ns, path + [mv]))
    return None


def check(sample=range(1, 41)):
    won = 0
    for n in sample:
        if solve(deal(n)) is not None:
            won += 1
    return won, len(list(sample))


if __name__ == '__main__':
    import time
    t = time.time()
    w, n = check()
    print(f'{w} of {n} deals won by the solver ({time.time() - t:.1f}s)')
