#!/usr/bin/env python3
"""Playtest every console with player bots, from a fresh power-on each time.

Each session boots the ROM with no save, goes through the title and the ops
menu with button presses like a person, picks sizes and levels on the set-up
screens with the d-pad, and plays with the console's bot (personas differ in
speed and care). Every frame goes through the explorer's checks
(tools/explore.py), and a broken rule is saved as a replay. The results, the
menu's status lines and a screenshot of each console go to the --out folder,
with results.json.

    python3 tools/playbot.py --out DIR            # every console
    python3 tools/playbot.py --only sweep,decrypt

Needs: pip install pyboy
"""
import argparse
import json
import os
import random
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import explore as ex                       # noqa: E402

STATE = ex.STATE


class Run:
    """A fresh boot with the checks on every frame; broken rules are kept,
    the first of each kind saved as a replay, and play goes on."""

    def __init__(self, name, out):
        self.name, self.out = name, out
        self.mc = ex.Machine(ex.ROM)
        self.checks = ex.Checks(self.mc)
        self.broken = []
        self.seen = set()

    def after_frame(self, out_dir):
        b = self.checks.frame()
        if not b:
            return
        key = (b['rule'], b.get('where'))
        self.broken.append(b)
        if key not in self.seen:
            self.seen.add(key)
            path = os.path.join(self.out, f"{self.name}-{b['rule']}-{len(self.seen)}.json")
            ex.save_replay(path, ex, bytes(self.mc.masks), self.mc.pokes, b, note='found by tools/playbot.py')
            b['replay'] = path
        print(f"   broke {b['rule']} at frame {b['frame']}: {b['detail']}")

    def stop(self):
        self.mc.stop()


class Player(ex.BotView):
    """harness.Game's calls on a recorded, checked Machine."""

    def __init__(self, run):
        self.ex = run
        super().__init__(run, run.out, end=1 << 40)
        self.tick(90)                   # power-on, like harness.Game

    def tick(self, n=1):
        for _ in range(n):
            self.mc.step(render=self.ex.checks.wants_screen(self.mc.frame))
            self.ex.after_frame(self.out)

    def wait_state(self, st, limit=600):
        for _ in range(limit):
            if self.state == STATE[st]:
                return True
            self.tick()
        return self.state == STATE[st]

    def wait(self, cond, limit=600):
        for _ in range(limit):
            if cond():
                return True
            self.tick()
        return cond()

    def settle(self, limit=120):
        for _ in range(limit):
            if self.state not in (STATE['FADEOUT'], STATE['FADEIN']):
                return True
            self.tick()
        return False

    def to_menu(self):
        self.wait_state('TITLE', 300)
        self.tick(30)
        self.press('start')
        return self.wait_state('MENU', 200) and self.settle()

    def open_console(self, n):
        self.settle()
        for _ in range(12):
            if self['wMenuSel'] == n:
                break
            self.press('down', 2, 4)
        assert self.state == STATE['MENU'] and self['wMenuSel'] == n, 'could not reach the console'
        self.press('a')
        self.wait_state('GAME', 200)
        self.settle()
        self.tick(10)

    def choose(self, var, want, limit=10):
        """Up/down on a set-up screen until the variable reads want."""
        for _ in range(limit):
            if self[var] == want:
                return True
            self.press('down', 2, 4)
        return self[var] == want

    def quit_round(self):
        """Start pauses a round in play; B on the pause bar quits to set-up."""
        self.press('start', 3, 10)
        self.press('b', 3, 10)
        self.settle()
        self.tick(20)

    def back_to_menu(self):
        for _ in range(6):
            if self.state == STATE['MENU']:
                break
            self.press('b', 3, 10)
            self.settle()
        self.wait_state('MENU', 200)
        self.settle()
        self.tick(20)

    def screen(self, path):
        self.mc.step(render=True)       # frames are drawn only now and then: draw this one
        self.ex.after_frame(self.out)
        self.pb.screen.image.save(path)

    def secs(self, frames):
        return round(frames / 60, 1)


def menu_status(p):
    """The six status lines as the menu shows them (text tiles are ASCII - 32)."""
    base, attr = p.SYMS['wMapT'], p.SYMS['wMapA']
    lines = []
    for y in range(18):
        row = ''.join(chr(p.m[base + y * 32 + x] + 32)
                      if p.m[attr + y * 32 + x] & 8 and p.m[base + y * 32 + x] < 64 else ' '
                      for x in range(20))
        lines.append(row.rstrip())
    return [ln.strip() for ln in lines if ln.strip()]


# ---------------------------------------------------------------- sessions

def survey(p, res):
    import puzzles
    import survey_bot
    p.open_console(0)
    personas = [('quick and careful', dict(think=(2, 4))),
                ('slow and careless', dict(think=(10, 30), careless=0.12, seed=3)),
                ('fills only, no X marks', dict(think=(4, 8), cross=False, seed=5))]
    plan = [(0, 4, 0), (1, 3, 1), (2, 2, 2)]        # pack, puzzles, persona
    res['puzzles'] = []
    for pack, count, who in plan:
        while p['wSvPack'] != pack:
            p.press('select', 2, 6)
            p.tick(4)
            p.settle()                  # a new pack fades in
        p.tick(10)
        p.press('a')
        p.settle()
        for k in range(count):
            p.tick(6)                   # the board fades in (a swap: fade out, enter, fade in)
            p.settle()
            assert p.wait(lambda: p.state == STATE['GAME'] and p['wSvMode'] == 1 and p['wSvDone'] == 0, 300), \
                'the puzzle did not open'
            p.settle()
            p.tick(10)
            name, kw = personas[who]
            bot = survey_bot.Bot(**kw)
            puz = p['wSvPuz']
            t0 = p.frames
            got = survey_bot.solve(p, bot)
            p.wait(lambda: p['wSvDone'] == 2, 400)
            res['puzzles'].append({
                'puzzle': puzzles.PUZZLES[puz].name, 'size': f"{p.at('wSvRec', ex.DEFS['PZ_W'])}x"
                f"{p.at('wSvRec', ex.DEFS['PZ_H'])}", 'player': name,
                'solved': p['wSvDone'] == 2 and got is not None,
                'minutes': round((p.frames - t0) / 3600, 1), 'presses': bot.presses,
                'wrong_fills_fixed': bot.mistakes, 'best_time_saved_s': p.word('wBest', 2 * puz)})
            if k == 0 and pack == 1:
                p.screen(os.path.join(p.out, 'survey-solved.png'))
            p.press('a' if k < count - 1 else 'b')
            p.settle()
            p.tick(20)
        p.wait(lambda: p['wSvMode'] == 0, 300)
        p.tick(10)
    p.tick(30)
    p.screen(os.path.join(p.out, 'survey-list.png'))
    res['pictures_solved_in_save'] = sum(p.bytes('wSolved', 48))


def sweep(p, res):
    import sweep_bot
    p.open_console(1)
    res['fields'] = []
    for size in (0, 1, 2):
        p.choose('wDsSize', size)
        for k in range(4):
            p.press('a')
            p.settle()
            p.tick(10)
            end, frames, guesses = sweep_bot.play(p, random.Random(size * 10 + k), think=2)
            res['fields'].append({'size': f"{p['wDsW']}x{p['wDsH']}, {p['wDsMines']} debris",
                                  'result': end, 'guesses': guesses, 'minutes': round(frames / 3600, 1)})
            if size == 1 and k == 0:
                p.tick(30)
                p.screen(os.path.join(p.out, 'sweep.png'))
            p.press('b')
            p.settle()
    res['clears_saved'] = p.word('wScores', 0)


def uplink(p, res):
    import uplink_bot
    p.open_console(2)
    res['networks'] = []
    for size in (0, 1, 2):
        p.choose('wUlSize', size)
        p.press('a')
        p.settle()
        p.tick(10)
        for k in range(3):
            frames = uplink_bot.play(p, think=3)
            res['networks'].append({'size': f"{p['wUlW']}x{p['wUlH']}", 'linked': frames is not None,
                                    'moves': p.word('wUlMoves'), 'minutes': round((frames or 0) / 3600, 1)})
            if size == 1 and k == 0:
                p.tick(30)
                p.screen(os.path.join(p.out, 'uplink.png'))
            p.press('a')
            p.tick(10)
        p.quit_round()
    res['networks_saved'] = p.word('wScores', 8)


def decrypt(p, res):
    import decrypt_bot
    p.open_console(3)
    res['codes'] = []
    for hard in (0, 1):
        p.choose('wDcHard', hard)
        p.press('a')
        p.settle()
        p.tick(10)
        for k in range(6):
            end, tries = decrypt_bot.play(p, random.Random(100 + 7 * hard + k), think=3)
            res['codes'].append({'mode': 'hard (repeats)' if hard else 'standard', 'result': end, 'tries': tries})
            if hard and k == 0:
                p.tick(30)
                p.screen(os.path.join(p.out, 'decrypt.png'))
            p.press('a')
            p.tick(10)
        p.quit_round()
    res['codes_broken_saved'] = p.word('wScores', 16)


def spectrum(p, res):
    import spectrum_bot
    p.open_console(4)
    res['games'] = []
    for lv, lname in enumerate(('Cadet', 'Officer', 'Commander')):
        for style in ('random', 'greedy', 'corners'):
            p.choose('wSpLevel', lv)
            p.press('a')
            p.settle()
            p.tick(10)
            t0 = p.frames
            r = spectrum_bot.play(p, style, random.Random(lv * 3 + len(style)))
            res['games'].append({'computer': lname, 'player': style,
                                 'score (player-computer)': f'{r[0]}-{r[1]}' if r else 'did not end',
                                 'result': ('win' if r[0] > r[1] else 'loss' if r[0] < r[1] else 'draw') if r else None,
                                 'minutes': round((p.frames - t0) / 3600, 1)})
            if lv == 2 and style == 'corners':
                p.tick(30)
                p.screen(os.path.join(p.out, 'spectrum.png'))
            p.press('b')
            p.settle()
    res['record_saved'] = {'wins': p.bytes('wScores', 3, 20), 'losses': p.bytes('wScores', 3, 23)}


def tracking(p, res):
    import tracking_bot
    p.open_console(5)
    res['shifts'] = []
    for lag, dead, boost in ((6, 1, 14), (12, 2, 14), (20, 3, 20), (30, 4, 24)):
        pcts, shift = tracking_bot.play_shift(p, lag=lag, dead=dead, boost_at=boost)
        res['shifts'].append({'reaction_ms': round(lag * 1000 / 60), 'passes_pct': pcts, 'shift_pct': shift})
        if lag == 12:
            p.screen(os.path.join(p.out, 'tracking.png'))
        p.press('a')
        p.tick(10)
    res['best_saved_pct'] = p.at('wScores', 26)
    res['shifts_saved'] = p.word('wScores', 27)


def frequency(p, res):
    import channels
    import frequency_bot
    p.open_console(6)
    res['plans'] = []
    people = [('quick', dict(think=2)), ('slow and careless', dict(think=10, careless=0.15)),
              ('steady', dict(think=5))]
    packs = channels.load()
    for pack, (name, kind, puz) in enumerate(packs):
        while p['wFqPack'] != pack:
            p.press('select', 2, 6)
        p.press('a')
        p.tick(6)
        p.settle()
        for k in range(3):
            assert p.wait(lambda: p['wFqMode'] == 1 and p['wFqDone'] == 0, 300), 'the plan did not open'
            p.settle()
            p.tick(10)
            who, kw = people[k]
            grid, even = frequency_bot.read_screen(p)
            t0 = p.frames
            if pack == 1 and k == 0:
                got = None
                # half the plan, then a picture of the board at work
                sol, _ = channels.logic(grid, even, 2)
                for v in (1, 2, 3):
                    frequency_bot.set_pen(p, v)
                    for r in range(6):
                        for c in range(6):
                            if sol[r][c] == v and not grid[r][c]:
                                frequency_bot.goto(p, r, c)
                                p.press('a', 2, 2)
                empty = [(r, c) for r in range(6) for c in range(6) if not p.at('wFqCell', r * 6 + c)]
                (r1, c1), (r2, c2) = empty[0], empty[-1]
                frequency_bot.goto(p, r1, c1)
                for v in (4, 5, 6):             # notes in one cell
                    frequency_bot.set_pen(p, v)
                    p.press('b', 2, 2)
                row = [p.at('wFqCell', r2 * 6 + c) for c in range(6)]
                clash = next(v for v in row if v)
                frequency_bot.set_pen(p, clash)
                frequency_bot.goto(p, r2, c2)
                p.press('a', 2, 2)              # a clash, red
                p.tick(20)
                p.screen(os.path.join(p.out, 'frequency.png'))
                p.press('a', 2, 2)              # and taken back
            got = frequency_bot.solve(p, rng=random.Random(pack * 10 + k), **kw)
            res['plans'].append({'pack': name, 'plan': k + 1, 'player': who, 'filed': got is not None,
                                 'minutes': round((p.frames - t0) / 3600, 1),
                                 'givens': sum(1 for r in grid for v in r if v)})
            p.tick(30)
            if pack == 2 and k == 0:
                p.screen(os.path.join(p.out, 'frequency-filed.png'))
            p.press('a' if k < 2 else 'b')
            p.tick(6)
            p.settle()
        p.wait(lambda: p['wFqMode'] == 0, 300)
        p.tick(10)
    p.screen(os.path.join(p.out, 'frequency-list.png'))
    res['filed_saved'] = bin(int.from_bytes(bytes(p.bytes('wScores2', 6)), 'little')).count('1')


def fleet(p, res):
    import fleet as fl
    import fleet_bot
    p.open_console(7)
    res['skies'] = []
    people = [('quick, marks sky too', dict(think=2, tidy=True)),
              ('slow and careless', dict(think=10, careless=0.15)), ('steady', dict(think=5))]
    for pack, pk in enumerate(fl.load()):
        while p['wFlPack'] != pack:
            p.press('select', 2, 6)
        p.press('a')
        p.tick(6)
        p.settle()
        for k in range(3):
            assert p.wait(lambda: p['wFlMode'] == 1 and p['wFlDone'] == 0, 300), 'the sky did not open'
            p.settle()
            p.tick(10)
            who, kw = people[k]
            t0 = p.frames
            if pack == 2 and k == 0:
                # part of the sky, with a clash, for the picture
                n, rows, cols, hints = fleet_bot.read_screen(p)
                sol = fl.solve(n, fl.FLEETS[n], rows, cols, hints)[0]
                done = 0
                for r in range(n):
                    for c in range(n):
                        if sol[r][c] and not fleet_bot.mark(p, r, c) & 0x80 and done < 9:
                            fleet_bot.goto(p, r, c)
                            p.press('a', 2, 2)
                            done += 1
                        elif not sol[r][c] and r < 3 and not fleet_bot.mark(p, r, c):
                            fleet_bot.goto(p, r, c)
                            p.press('b', 2, 2)
                p.tick(20)
                p.screen(os.path.join(p.out, 'fleet.png'))
            got = fleet_bot.solve(p, rng=random.Random(pack * 10 + k), **kw)
            res['skies'].append({'pack': pk['name'], 'sky': k + 1, 'player': who, 'plotted': got is not None,
                                 'minutes': round((p.frames - t0) / 3600, 1)})
            p.tick(30)
            if pack == 1 and k == 0:
                p.screen(os.path.join(p.out, 'fleet-plotted.png'))
            p.press('a' if k < 2 else 'b')
            p.tick(6)
            p.settle()
        p.wait(lambda: p['wFlMode'] == 0, 300)
        p.tick(10)
    p.screen(os.path.join(p.out, 'fleet-list.png'))
    res['found_saved'] = bin(int.from_bytes(bytes(p.bytes('wScores2', 6, 96)), 'little')).count('1')


def relay_net(p, res):
    import relay as rl
    import relay_bot
    p.open_console(8)
    res['networks'] = []
    people = [('quick', dict(think=2)), ('slow and careless', dict(think=10, careless=0.2)),
              ('steady', dict(think=5))]
    for pack, pk in enumerate(rl.load()):
        while p['wRnPack'] != pack:
            p.press('select', 2, 6)
        p.press('a')
        p.tick(6)
        p.settle()
        for k in range(3):
            assert p.wait(lambda: p['wRnMode'] == 1 and p['wRnDone'] == 0, 300), 'the network did not open'
            p.settle()
            p.tick(10)
            who, kw = people[k]
            t0 = p.frames
            if pack == 2 and k == 0:
                # half the links, and one too many, for the picture
                w, h, towers = relay_bot.read_screen(p)
                sol = rl.solve(w, h, towers)[0]
                edges = rl.edges_of(w, h, towers)
                for e, (a, b, cells) in enumerate(edges[:len(edges) // 2]):
                    ra, ca, _ = towers[a]
                    d = 'right' if towers[b][0] == ra else 'down'
                    relay_bot.goto(p, ra, ca)
                    for _ in range(sol[e] or (1 if e == 0 else 0)):
                        relay_bot.link(p, d)
                p.tick(20)
                p.screen(os.path.join(p.out, 'relay.png'))
                for e, (a, b, cells) in enumerate(edges):      # clear it all again
                    ra, ca, _ = towers[a]
                    d = 'right' if towers[b][0] == ra else 'down'
                    relay_bot.goto(p, ra, ca)
                    relay_bot.link(p, d, 'b')
            got = relay_bot.solve(p, rng=random.Random(pack * 10 + k), **kw)
            res['networks'].append({'pack': pk['name'], 'network': k + 1, 'player': who,
                                    'linked': got is not None, 'minutes': round((p.frames - t0) / 3600, 1),
                                    'towers': len(relay_bot.read_screen(p)[2])})
            p.tick(30)
            if pack == 1 and k == 0:
                p.screen(os.path.join(p.out, 'relay-linked.png'))
            p.press('a' if k < 2 else 'b')
            p.tick(6)
            p.settle()
        p.wait(lambda: p['wRnMode'] == 0, 300)
        p.tick(10)
    res['linked_saved'] = bin(int.from_bytes(bytes(p.bytes('wScores2', 6, 192)), 'little')).count('1')


def hangar(p, res):
    import hangar as hg
    import hangar_bot
    p.open_console(9)
    res['levels'] = []
    people = [('quick', dict(think=2)), ('wanders and undoes', dict(think=8, wander=0.3)),
              ('steady', dict(think=5))]
    for pack, pk in enumerate(hg.load()):
        while p['wHgPack'] != pack:
            p.press('select', 2, 6)
        if pack == 0:
            p.tick(10)
            p.screen(os.path.join(p.out, 'hangar-list.png'))
        p.press('a')
        p.tick(6)
        p.settle()
        for k in range(3):
            assert p.wait(lambda: p['wHgMode'] == 1 and p['wHgDone'] == 0, 300), 'the level did not open'
            p.settle()
            p.tick(10)
            who, kw = people[k]
            if pack == 2 and k == 0:
                p.screen(os.path.join(p.out, 'hangar.png'))
            t0 = p.frames
            got = hangar_bot.solve(p, rng=random.Random(pack * 10 + k), **kw)
            n = p['wHgPuz'] - 10 * pack
            lv = pk['levels'][n]
            res['levels'].append({'pack': pk['name'], 'level': n + 1, 'player': who, 'cleared': got is not None,
                                  'par': lv['par'], 'pushes': got[0] if got else None,
                                  'moves': got[1] if got else None,
                                  'minutes': round((p.frames - t0) / 3600, 1)})
            p.tick(30)
            if pack == 1 and k == 0:
                p.screen(os.path.join(p.out, 'hangar-cleared.png'))
            p.press('a' if k < 2 else 'b')
            p.tick(6)
            p.settle()
        p.wait(lambda: p['wHgMode'] == 0, 300)
        p.tick(10)
    res['cleared_saved'] = sum(1 for i in range(30) if p.at('wScores2', 288 + i))


def night_patience(p, res):
    import patience_bot
    p.open_console(10)
    p.tick(10)
    p.screen(os.path.join(p.out, 'patience-list.png'))
    res['deals'] = []
    people = [('quick', dict(think=1)), ('fidgety', dict(think=6, fidget=0.25)), ('steady', dict(think=3))]
    # deals 1-6 one after another, then 6 random ones from the deal screen
    p.press('a')
    for k in range(12):
        if k >= 6:
            p.wait(lambda: p['wPtMode'] == 0, 300)
            p.settle()
            p.tick(10)
            p.press('select', 2, 6)
            p.press('a')
        assert p.wait(lambda: p['wPtMode'] == 1 and p['wPtLive'] and not p['wPtDone'], 300), 'no deal'
        p.settle()
        p.tick(10)
        deal = p.word('wPtDeal')
        if k == 1:
            p.screen(os.path.join(p.out, 'patience.png'))
        who, kw = people[k % 3]
        t0 = p.frames
        got = patience_bot.solve(p, rng=random.Random(k), **kw)
        res['deals'].append({'deal': deal, 'player': who, 'won': bool(got and got > 0),
                             'rules_matched': got != -1, 'moves': got if got and got > 0 else None,
                             'minutes': round((p.frames - t0) / 3600, 1)})
        p.tick(30)
        if k == 0:
            p.screen(os.path.join(p.out, 'patience-won.png'))
        p.press('a' if k < 5 else 'b')
        p.tick(6)
        p.settle()
    p.wait(lambda: p['wPtMode'] == 0, 300)
    p.tick(10)
    save = [p.at('wScores2', 352 + i) for i in range(16)]
    res['won_saved'] = save[0] | save[1] << 8
    res['played_saved'] = save[2] | save[3] << 8
    res['best_streak'] = save[7]


def docking(p, res):
    import docking as dk
    import docking_bot
    p.open_console(11)
    p.tick(10)
    res['flights'] = []
    # three pilots: quick hands, a beat slower, and slow (reaction lag in frames)
    for lag, who in ((0, 'quick (0 ms lag)'), (8, 'average (133 ms lag)'), (16, 'slow (267 ms lag)')):
        for i in range(len(dk.APPROACHES)):
            while p['wDkSel'] != i:
                p.press('down' if p['wDkSel'] < i else 'up', 2, 4)
            p.press('a')
            p.tick(6)
            p.settle()
            p.tick(10)
            if lag == 0 and i == 4:
                p.screen(os.path.join(p.out, 'docking.png'))
            t0 = p.frames
            end, fuel = docking_bot.fly(p, lag=lag)
            a = dk.APPROACHES[i]
            res['flights'].append({'approach': f"{i + 1} {a['name']}", 'pilot': who, 'end': end or 'out of time',
                                   'stars': dk.stars(a, fuel) if end == 'docked' else 0,
                                   'seconds': round((p.frames - t0) / 60, 1)})
            p.tick(30)
            if lag == 0 and i == 0:
                p.screen(os.path.join(p.out, 'docking-docked.png'))
            p.press('b')
            p.tick(6)
            p.settle()
            p.wait(lambda: p['wDkMode'] == 0, 300)
            p.tick(10)
    p.screen(os.path.join(p.out, 'docking-list.png'))
    res['docked_saved'] = sum(1 for i in range(10) if p.at('wScores2', 368 + i))


def full_shift(p, res):
    import build
    import docking_bot
    import fleet_bot
    import frequency_bot
    import hangar_bot
    import relay_bot
    import survey_bot
    res['shifts'] = []
    for n in range(2):
        p.press('start')
        steps = []
        for step, (key, tasks) in enumerate(build.SHIFT):
            assert p.wait(lambda: p.state == STATE['GAME'] and p['wShift'] == step + 1, 600), f'step {step + 1}'
            p.settle()
            p.tick(20)
            if n == 0 and key == 'hangar':
                p.screen(os.path.join(p.out, 'shift-hangar.png'))
            t0 = p.frames
            if key == 'survey':
                ok = survey_bot.solve(p, survey_bot.Bot()) is not None
                p.wait(lambda: p['wSvDone'] == 2, 600)
            elif key == 'frequency':
                ok = bool(frequency_bot.solve(p))
            elif key == 'fleet':
                ok = bool(fleet_bot.solve(p))
            elif key == 'relay':
                ok = bool(relay_bot.solve(p, rng=random.Random(n)))
            elif key == 'hangar':
                ok = bool(hangar_bot.solve(p))
            else:
                ok = docking_bot.fly(p)[0] == 'docked'
            steps.append({'console': key, 'task': tasks[n], 'done': ok, 'seconds': round((p.frames - t0) / 60, 1)})
            p.tick(40)
            p.press('a')
        assert p.wait(lambda: p.state == STATE['MENU'] and p['wShift'] == 0, 600), 'back to the menu'
        p.settle()
        p.tick(10)
        if n == 0:
            p.screen(os.path.join(p.out, 'shift-done.png'))
        secs = p.word('wShiftSecs')
        res['shifts'].append({'shift': n + 1, 'steps': steps, 'minutes': f'{secs // 60}:{secs % 60:02}',
                              'best': p['wShiftShow'] == 2})
    sv = [p.at('wScores2', 384 + i) for i in range(7)]
    res['shifts_saved'] = sv[0] | sv[1] << 8


def masher(p, res):
    pol = ex.Policy(random.Random(42))
    pol.kind = 'masher'
    minutes = 6
    seen = set()
    for _ in range(minutes * 3600):
        p.mc.set(pol.next(p.mc))
        p.tick()
        if p.state == STATE['GAME']:
            seen.add(ex.console(p.mc))
    p.let_go()
    res['minutes'] = minutes
    res['consoles_reached'] = sorted(seen)


SESSIONS = [('survey', survey), ('sweep', sweep), ('uplink', uplink), ('decrypt', decrypt),
            ('spectrum', spectrum), ('tracking', tracking), ('frequency', frequency),
            ('fleet', fleet), ('relay', relay_net), ('hangar', hangar), ('patience', night_patience), ('docking', docking), ('shift', full_shift), ('masher', masher)]


def run_all(out, only=()):
    """Every session (or those named), from fresh boots; results.json and the
    sessions' pictures go to out. Returns the results."""
    os.makedirs(out, exist_ok=True)
    import datetime
    results = {'rom_sha1': ex.sha1(ex.ROM), 'date': datetime.date.today().isoformat(), 'sessions': {}}
    for name, fn in SESSIONS:
        if only and name not in only:
            continue
        print(f'== {name}')
        t0 = time.time()
        run = Run(name, out)
        p = Player(run)
        res = {}
        try:
            p.to_menu()
            fn(p, res)
            if name != 'masher':
                p.back_to_menu()
                res['menu'] = menu_status(p)
            res['ok'] = True
        except Exception as e:                  # a bot that cannot go on is a finding too
            import traceback
            traceback.print_exc()
            res['ok'] = False
            res['error'] = f'{type(e).__name__}: {e}'
        res['minutes_played'] = round(p.frames / 3600, 1)
        res['wall_seconds'] = round(time.time() - t0)
        res['rules_broken'] = [{k: v for k, v in b.items()} for b in run.broken[:20]]
        res['rules_broken_count'] = len(run.broken)
        run.stop()
        results['sessions'][name] = res
        print(json.dumps({k: v for k, v in res.items() if k not in ('menu',)}, indent=1)[:3000])
        json.dump(results, open(os.path.join(out, 'results.json'), 'w'), indent=1)
    return results


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--out', default='playtest')
    ap.add_argument('--only', default='')
    a = ap.parse_args()
    run_all(a.out, [s for s in a.only.split(',') if s])


if __name__ == '__main__':
    main()
