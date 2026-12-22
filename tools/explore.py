#!/usr/bin/env python3
"""Save-state explorer, record and replay, and per-frame checks for Night Shift.

The explorer works like Go-Explore (Ecoffet et al., Nature 2021): it keeps an
archive of *cells* (a coarse summary of the game's state read from RAM: which
screen, which console, its mode, size or level, how far the round has got,
how much is saved ...), keeps a PyBoy save state for each, and again and again
picks a rarely tried cell, loads it and plays a short burst from there. A burst
is either a player bot for the console that is open (the same bots the tests
use: line logic for Sky Survey, a minesweeper solver, a rotation solver, a
code breaker, three reversi styles, a reaction-lag tracker) or a masher:
random buttons held for a while, Start and Select now and then.

Every frame goes through CHECKS: rules that must always hold (the CPU is in
ROM, VBlank work ends before line 153, the state is a real one, the main loop
runs, the save stays valid, nothing earned is lost, counters never go down,
best results never get worse, cursors stay on their boards, a Sky Survey
grid is only called solved when it matches the picture ...). A broken rule is
saved as a replay: the buttons held on every frame from power-on (and any RAM
a bot set), shrunk by blanking stretches of input while the same rule still
breaks.

    python3 tools/explore.py                          # 10 minutes of exploring
    python3 tools/explore.py --minutes 30 --out DIR   # longer, keep the report
    python3 tools/explore.py --replay FILE.json       # play a replay, say what breaks
    python3 tools/explore.py --shrink FILE.json       # make a replay shorter

Needs: pip install pyboy
"""
import argparse
import hashlib
import io
import json
import math
import os
import random
import shutil
import sys
import tempfile
import time
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

# ======================================================================== engine
# (the same in every game's repository; only the ADAPTER part below differs)

BUTTONS = ('a', 'b', 'select', 'start', 'right', 'left', 'up', 'down')
BIT = {b: 1 << i for i, b in enumerate(BUTTONS)}


def mask_of(buttons):
    m = 0
    for b in buttons:
        m |= BIT[b]
    return m


def rle(masks):
    out = []
    for v in masks:
        if out and out[-1][0] == v:
            out[-1][1] += 1
        else:
            out.append([v, 1])
    return out


def unrle(pairs):
    out = bytearray()
    for v, n in pairs:
        out += bytes([v]) * n
    return out


def sha1(path):
    return hashlib.sha1(open(path, 'rb').read()).hexdigest()


class Machine:
    """One PyBoy boot that records every frame's buttons and every RAM poke, so
    the run can be played again exactly from power-on."""

    def __init__(self, rom, cgb=True):
        from pyboy import PyBoy
        self.tmp = tempfile.mkdtemp(prefix='explore-')
        self.path = os.path.join(self.tmp, os.path.basename(rom))
        shutil.copy(rom, self.path)
        self.pb = PyBoy(self.path, window='null', sound_emulated=False, cgb=cgb)
        self.pb.set_emulation_speed(0)
        self.m = self.pb.memory
        self.mask = 0
        self.masks = bytearray()        # buttons held on each frame
        self.pokes = []                 # [frame, address, value]

    @property
    def frame(self):
        return len(self.masks)

    def set(self, mask):
        if mask == self.mask:
            return
        for b in BUTTONS:
            bit = BIT[b]
            if (self.mask & bit) and not (mask & bit):
                self.pb.button_release(b)
            elif (mask & bit) and not (self.mask & bit):
                self.pb.button_press(b)
        self.mask = mask

    def poke(self, addr, value):
        self.pokes.append([self.frame, addr, value])
        self.m[addr] = value

    def step(self, render=False):
        self.masks.append(self.mask)
        self.pb.tick(1, render)

    @property
    def pc(self):
        return self.pb.register_file.PC

    def snapshot(self):
        f = io.BytesIO()
        self.pb.save_state(f)
        return {'state': zlib.compress(f.getvalue(), 1), 'masks': bytes(self.masks),
                'pokes': [p[:] for p in self.pokes], 'mask': self.mask}

    def restore(self, snap):
        self.pb.load_state(io.BytesIO(zlib.decompress(snap['state'])))
        self.masks = bytearray(snap['masks'])
        self.pokes = [p[:] for p in snap['pokes']]
        # the saved state holds the joypad; release and press to match it
        for b in BUTTONS:
            self.pb.button_release(b)
        want = snap['mask']
        for b in BUTTONS:
            if want & BIT[b]:
                self.pb.button_press(b)
        self.mask = want

    def stop(self):
        self.pb.stop(save=False)
        shutil.rmtree(self.tmp, ignore_errors=True)


def replay(adapter, data, upto=None, checks=True):
    """Play a replay from power-on. Returns (broken rule or None, Machine)."""
    masks = unrle(data['masks'])
    if data.get('rom_sha1') and data['rom_sha1'] != sha1(adapter.ROM):
        print('  (this replay was made on another build; it plays, but may go elsewhere)')
    pokes = {}
    for f, a, v in data.get('pokes', []):
        pokes.setdefault(f, []).append((a, v))
    mc = Machine(adapter.ROM, cgb=data.get('cgb', True))
    ck = adapter.Checks(mc) if checks else None
    end = len(masks) if upto is None else min(upto, len(masks))
    broken = None
    for f in range(end):
        for a, v in pokes.get(f, ()):
            mc.poke(a, v)
        mc.set(masks[f])
        mc.step(render=ck is not None and ck.wants_screen(mc.frame))
        if ck:
            broken = ck.frame()
            if broken:
                break
    return broken, mc


def save_replay(path, adapter, masks, pokes, broken, note=''):
    data = {
        'game': adapter.NAME, 'rom_sha1': sha1(adapter.ROM), 'cgb': True,
        'rule': broken['rule'] if broken else None,
        'detail': broken.get('detail') if broken else None,
        'frame': broken['frame'] if broken else len(masks),
        'status': 'open', 'note': note,
        'masks': rle(masks), 'pokes': pokes,
    }
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    json.dump(data, open(path, 'w'))
    return data


def shrink(adapter, data, budget=60, log=print):
    """Blank stretches of input (ddmin style) while the same rule still breaks.
    Pokes stay as they are (a bot's set-up). Returns the smaller replay."""
    rule = data['rule']
    masks = unrle(data['masks'])[:data['frame'] + 1]
    tries = 0

    def still_breaks(ms):
        nonlocal tries
        tries += 1
        d = dict(data, masks=rle(ms))
        broken, mc = replay(adapter, d)
        mc.stop()
        return broken if broken and broken['rule'] == rule else None

    first = still_breaks(masks)
    if not first:
        log('  shrink: the replay no longer breaks the rule')
        return data
    masks = masks[:first['frame'] + 1]
    chunk = max(1, len(masks) // 2)
    while chunk >= 30 and tries < budget:
        changed = False
        start = 0
        while start < len(masks) and tries < budget:
            seg = masks[start:start + chunk]
            if any(seg):
                trial = masks[:start] + bytes(len(seg)) + masks[start + chunk:]
                b = still_breaks(trial)
                if b:
                    masks = trial[:b['frame'] + 1]
                    changed = True
            start += chunk
        if not changed:
            chunk //= 2
    b = still_breaks(masks)
    pressed = sum(1 for v in masks if v)
    log(f'  shrink: {tries} tries, {len(masks)} frames, buttons down on {pressed}')
    out = dict(data, masks=rle(masks), frame=b['frame'] if b else data['frame'])
    out['shrunk'] = True
    return out


class Broken(Exception):
    pass


class Explorer:
    """Go-Explore with save states: archive of cells, pick, return, explore."""

    def __init__(self, adapter, seed=1, burst=(240, 900), log=print):
        self.ad = adapter
        self.rng = random.Random(seed)
        self.burst = burst
        self.log = log
        self.mc = Machine(adapter.ROM)
        self.checks = adapter.Checks(self.mc)
        self.policy = adapter.Policy(self.rng)
        self.archive = {}               # cell -> {'snap', 'chosen', 'seen', 'found_at'}
        self.broken = []                # replays written
        self.rules_seen = set()
        self.frames = 0
        self.t0 = time.time()
        self.timeline = []

    def add(self, cell):
        a = self.archive.get(cell)
        if a is None:
            self.archive[cell] = {'snap': self.mc.snapshot(), 'chosen': 0, 'seen': 1,
                                  'found_at': round(time.time() - self.t0, 1),
                                  'frame': self.mc.frame}
            return True
        a['seen'] += 1
        # keep the shorter way to reach a cell (a smaller replay if it breaks)
        if self.mc.frame < a['frame'] * 0.7:
            a['snap'], a['frame'] = self.mc.snapshot(), self.mc.frame
        return False

    def pick(self):
        cells = list(self.archive)
        w = [1 / math.sqrt(1 + self.archive[c]['chosen']) + 0.5 / math.sqrt(self.archive[c]['seen'])
             + self.ad.depth(c) for c in cells]
        c = self.rng.choices(cells, w)[0]
        self.archive[c]['chosen'] += 1
        return c

    def after_frame(self, out_dir):
        """Checks and archive after each frame; raises Broken to end the burst."""
        self.frames += 1
        broken = self.checks.frame()
        if broken:
            self.on_broken(broken, out_dir)
            raise Broken()
        if self.mc.frame % 30 == 0:
            c = self.ad.cell(self.mc)
            if c is not None:
                self.add(c)

    def run_burst(self, frames, out_dir):
        self.policy.reset()
        end = self.mc.frame + frames
        try:
            driver = getattr(self.policy, 'drive', None)
            if driver and driver(self, end, out_dir):
                return True
            while self.mc.frame < end:
                self.mc.set(self.policy.next(self.mc))
                self.mc.step(render=self.checks.wants_screen(self.mc.frame))
                self.after_frame(out_dir)
        except Broken:
            return False
        return True

    def on_broken(self, broken, out_dir):
        key = (broken['rule'], broken.get('where'))
        self.log(f"  broke: {broken['rule']} at frame {broken['frame']} ({broken.get('detail')})")
        if key in self.rules_seen:
            return
        self.rules_seen.add(key)
        path = os.path.join(out_dir, f"{self.ad.NAME}-{broken['rule']}-{len(self.broken) + 1}.json")
        save_replay(path, self.ad, bytes(self.mc.masks), self.mc.pokes, broken,
                    note='found by tools/explore.py')
        self.broken.append({'path': path, **broken})

    def run(self, minutes, out_dir):
        self.ad.boot(self.mc)
        self.add(self.ad.cell(self.mc) or ('boot',))
        end = self.t0 + minutes * 60
        rounds = 0
        while time.time() < end:
            cell = self.pick()
            self.mc.restore(self.archive[cell]['snap'])
            self.checks.reset()
            self.run_burst(self.rng.randint(*self.burst), out_dir)
            rounds += 1
            if rounds % 25 == 0:
                el = time.time() - self.t0
                self.timeline.append([round(el), len(self.archive), self.frames])
                self.log(f'  {el / 60:4.1f} min: {len(self.archive)} cells, '
                         f'{self.frames / 3600:.0f} min of play, {len(self.broken)} rules broken')
        return self.report(rounds)

    def report(self, rounds):
        cells = list(self.archive)
        return {
            'game': self.ad.NAME, 'rom_sha1': sha1(self.ad.ROM),
            'minutes_wall': round((time.time() - self.t0) / 60, 1),
            'minutes_played': round(self.frames / 3600, 1), 'bursts': rounds,
            'cells': len(cells), 'coverage': self.ad.coverage(cells),
            'deepest': [list(c) for c in sorted(cells, key=self.ad.depth, reverse=True)[:5]],
            'broken': [{k: v for k, v in b.items()} for b in self.broken],
            'timeline': self.timeline,
        }


def main(adapter):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--minutes', type=float, default=10)
    ap.add_argument('--seed', type=int, default=1)
    ap.add_argument('--out', default=os.path.join(tempfile.gettempdir(), adapter.NAME + '-explore'))
    ap.add_argument('--replay')
    ap.add_argument('--shrink')
    ap.add_argument('--budget', type=int, default=60, help='replays to spend shrinking')
    ap.add_argument('--no-shrink', action='store_true')
    a = ap.parse_args()
    if a.replay:
        data = json.load(open(a.replay))
        broken, mc = replay(adapter, data)
        mc.stop()
        print(f"{a.replay}: {'breaks ' + broken['rule'] + ' at frame ' + str(broken['frame']) if broken else 'plays through, no rule broken'}")
        sys.exit(1 if broken else 0)
    if a.shrink:
        data = json.load(open(a.shrink))
        json.dump(shrink(adapter, data, a.budget), open(a.shrink, 'w'))
        return
    os.makedirs(a.out, exist_ok=True)
    print(f'exploring {adapter.NAME} for {a.minutes} minutes (seed {a.seed}), replays to {a.out}')
    ex = Explorer(adapter, seed=a.seed, burst=getattr(adapter, 'BURST', (240, 900)))
    rep = ex.run(a.minutes, a.out)
    ex.mc.stop()
    if not a.no_shrink:
        for b in rep['broken']:
            data = json.load(open(b['path']))
            small = shrink(adapter, data, a.budget)
            json.dump(small, open(b['path'], 'w'))
            b['frames_after_shrink'] = small['frame']
    json.dump(rep, open(os.path.join(a.out, 'report.json'), 'w'), indent=1)
    print(json.dumps({k: rep[k] for k in ('cells', 'minutes_played', 'coverage')}, indent=1))
    print(f"{len(rep['broken'])} rules broken" + ''.join(f"\n  {b['rule']}: {b['path']}" for b in rep['broken']))


# ======================================================================= adapter
# Night Shift: what a cell is, the rules every frame must keep, how to play.

ROM = os.environ.get('NS_ROM') or os.path.join(ROOT, 'NightShift.gbc')
NAME = 'nightshift'
SYMS = json.load(open(os.path.splitext(ROM)[0] + '.sym.json'))
STATE = {'TITLE': 0, 'MENU': 1, 'GAME': 2, 'FADEOUT': 3, 'FADEIN': 4, 'DMG': 5}
STATE_NAME = {v: k for k, v in STATE.items()}
BURST = (600, 3600)                 # frames per burst: 10 s to a minute
NUM_PUZ = 48


def _defs():
    out = {}
    for line in open(os.path.join(ROOT, 'src', 'gen', 'defs.inc')):
        if line.startswith('DEF '):
            _, k, _, v = line.split()[:4]
            out[k] = int(v[1:], 16) if v.startswith('$') else int(v)
    return out


DEFS = _defs()
import build  # noqa: E402
CONSOLES = [k for k, _, _ in build.CONSOLES if k and k.upper() + '_BANK' in DEFS]
BANK_OF = {name: DEFS[name.upper() + '_BANK'] for name in CONSOLES}
CONSOLE_OF = {b: n for n, b in BANK_OF.items()}
# the save's score block (offsets into wScores): counters only go up; bests
# only get better (lo: lower is better, hi: higher is better; 0 = none yet)
COUNTERS = {'sweep clears': (0, 2), 'uplink networks': (8, 2), 'decrypt broken': (16, 2),
            'spectrum results': (20, 6), 'tracking shifts': (27, 2)}
BESTS_LO = {'sweep best': (2, 3, 2), 'uplink best': (10, 3, 2), 'decrypt fewest': (18, 2, 1)}
BESTS_HI = {'tracking best': (26, 1, 1)}
# the second floor's block (offsets into wScores2): bit fields that only gain
# bits, and best values (lower is better, 0 = none)
def _hangar_pars():
    import hangar
    return [lv['par'] for pk in hangar.load() for lv in pk['levels']]


HANGAR_PARS = _hangar_pars()
SYMS_WAIT = json.load(open(os.path.splitext(ROM)[0] + '.sym.json'))['WaitVBlank']
BITS2 = {'frequency solved': (0, 6), 'fleet found': (96, 6), 'relay linked': (192, 6)}
BESTS2_LO = {'frequency best': (6, 40, 2), 'fleet best': (102, 36, 2), 'relay best': (198, 36, 2),
             'hangar best pushes': (288, 30, 1), 'patience best time': (356, 1, 2),
             'full shift best time': (386, 1, 2)}
GAINS2 = {'docking best fuel': (368, 10)}     # bests that only go up
COUNTS2 = {'patience won': 352, 'patience played': 354, 'docking docks': 378, 'docking lost flights': 380,
           'full shifts done': 384}


def syms_of(mc):
    return getattr(mc, 'syms', SYMS)


def rd(mc, name, off=0):
    return mc.m[syms_of(mc)[name] + off]


def rd16(mc, name, off=0):
    return rd(mc, name, off) | rd(mc, name, off + 1) << 8


def boot(mc):
    for _ in range(120):
        mc.step()


def console(mc):
    return CONSOLE_OF.get(rd(mc, 'wGameBank'))


def solved_count(mc):
    base = syms_of(mc)['wSolved']
    return sum(1 for i in range(NUM_PUZ) if mc.m[base + i])


def scores(mc):
    base = syms_of(mc)['wScores']
    return [mc.m[base + i] for i in range(32)]


def scores2(mc):
    base = syms_of(mc)['wScores2']
    return [mc.m[base + i] for i in range(400)]


def game_cell(mc, name):
    """Where a console is: its screen, size or level, and how far the round has got."""
    if name == 'survey':
        if rd(mc, 'wSvMode') == 0:
            return ('list', rd(mc, 'wSvPack'))
        rows = 12 if rd(mc, 'wSvPuz') >= 36 else 10 if rd(mc, 'wSvPuz') >= 12 else 5
        return ('board', rd(mc, 'wSvPuz') // 6, rd(mc, 'wSvOKN') * 4 // (2 * rows + 1),
                rd(mc, 'wSvDone'), rd(mc, 'wSvPause') > 0)
    if name == 'sweep':
        if rd(mc, 'wDsMode') == 0:
            return ('setup', rd(mc, 'wDsSize'))
        W, H = rd(mc, 'wDsW'), rd(mc, 'wDsH')
        left = rd16(mc, 'wDsLeft')
        total = max(1, W * H - rd(mc, 'wDsMines'))
        return ('field', rd(mc, 'wDsSize'), rd(mc, 'wDsPlaced'), 4 - 4 * left // total,
                rd(mc, 'wDsEnd'), rd(mc, 'wDsPause') > 0)
    if name == 'uplink':
        if rd(mc, 'wUlMode') == 0:
            return ('setup', rd(mc, 'wUlSize'))
        n = max(1, rd(mc, 'wUlN'))
        return ('net', rd(mc, 'wUlSize'), rd(mc, 'wUlLitN') * 4 // n, rd(mc, 'wUlDone'),
                rd(mc, 'wUlPause') > 0)
    if name == 'decrypt':
        if rd(mc, 'wDcMode') == 0:
            return ('setup', rd(mc, 'wDcHard'))
        return ('code', rd(mc, 'wDcHard'), rd(mc, 'wDcRow') // 2, rd(mc, 'wDcEnd'),
                rd(mc, 'wDcPause') > 0)
    if name == 'spectrum':
        if rd(mc, 'wSpMode') == 0:
            return ('setup', rd(mc, 'wSpLevel'))
        discs = sum(1 for i in range(64) if rd(mc, 'wSpB', i))
        return ('board', rd(mc, 'wSpLevel'), discs // 12, rd(mc, 'wSpEnd'), rd(mc, 'wSpPause') > 0)
    if name == 'tracking':
        return ('shift', rd(mc, 'wTpPhase'), rd(mc, 'wTpPass'), rd(mc, 'wTpOver'))
    if name == 'frequency':
        if rd(mc, 'wFqMode') == 0:
            return ('list', rd(mc, 'wFqPack'))
        filled = sum(1 for i in range(36) if rd(mc, 'wFqCell', i))
        return ('board', rd(mc, 'wFqPuz') // 4, filled // 9, rd(mc, 'wFqDone'), rd(mc, 'wFqPause') > 0)
    if name == 'fleet':
        if rd(mc, 'wFlMode') == 0:
            return ('list', rd(mc, 'wFlPack'))
        marked = sum(1 for i in range(144) if rd(mc, 'wFlMark', i) & 3)
        return ('board', rd(mc, 'wFlPuz') // 4, marked // 25, rd(mc, 'wFlDone'), rd(mc, 'wFlPause') > 0)
    if name == 'relay':
        if rd(mc, 'wRnMode') == 0:
            return ('list', rd(mc, 'wRnPack'))
        linked = sum(1 for i in range(64) if rd(mc, 'wRnCell', i) & 0x30)
        return ('board', rd(mc, 'wRnPuz') // 4, linked // 8, rd(mc, 'wRnDone'), rd(mc, 'wRnPause') > 0)
    if name == 'docking':
        if rd(mc, 'wDkMode') == 0:
            return ('list', rd(mc, 'wDkSel') // 4)
        return ('flight', rd(mc, 'wDkPuz') // 3, rd(mc, 'wDkX', 1) // 40, rd(mc, 'wDkY', 1) // 40,
                min(rd(mc, 'wDkFuel', 1), 3), rd(mc, 'wDkEnd'), rd(mc, 'wDkPause') > 0)
    if name == 'patience':
        if rd(mc, 'wPtMode') == 0:
            return ('list',)
        up = sum(rd(mc, 'wPtFound', i) for i in range(4))
        racks = sum(1 for i in range(4) if rd(mc, 'wPtCell', i) != 0xFF)
        return ('table', up // 6, racks, rd(mc, 'wPtSel') != 0xFF, rd(mc, 'wPtDone'), rd(mc, 'wPtPause') > 0)
    if name == 'hangar':
        if rd(mc, 'wHgMode') == 0:
            return ('list', rd(mc, 'wHgPack'))
        loaded = sum(1 for i in range(80) if rd(mc, 'wHgCell', i) & 7 == 6)
        return ('board', rd(mc, 'wHgPuz') // 3, loaded, min(rd(mc, 'wHgPushes') // 8, 6), rd(mc, 'wHgDone'),
                rd(mc, 'wHgPause') > 0)
    return ('?',)


def cell(mc):
    st = rd(mc, 'wState')
    if st not in STATE_NAME or st in (STATE['FADEOUT'], STATE['FADEIN']):
        return None
    name = STATE_NAME[st]
    n = solved_count(mc)
    solved = n if n < 6 else 6 + n // 6         # pictures solved, coarser past 6
    if name == 'GAME':
        con = console(mc)
        return ('GAME', con) + game_cell(mc, con) + (solved,)
    if name == 'MENU':
        return ('MENU', rd(mc, 'wMenuSel'), rd(mc, 'wOptSound') * 2 + rd(mc, 'wOptMusic'), solved)
    return (name,)


def depth(c):
    if c[0] != 'GAME':
        return 0.02 * c[-1] if c[0] == 'MENU' else 0
    d = 0.02 * c[-1]
    nums = [v for v in c[3:-1] if isinstance(v, int)]
    return d + 0.05 * sum(nums[:3])


def coverage(cells):
    games = [c for c in cells if c[0] == 'GAME']
    by = {}
    for c in games:
        by.setdefault(c[1], set()).add(c[2:-1])
    out = {
        'screens': sorted({c[0] for c in cells}),
        'consoles_opened': sorted(by),
        'menu_lines_seen': sorted({c[1] for c in cells if c[0] == 'MENU'}),
        'sound_options_seen': sorted({c[2] for c in cells if c[0] == 'MENU'}),
        'pictures_solved_bucket': max([c[-1] for c in cells if c[0] in ('GAME', 'MENU')] or [0]),
    }
    for con, s in sorted(by.items()):
        play = [x for x in s if x[0] not in ('list', 'setup')]
        d = {'cells': len(s), 'screens': sorted({x[0] for x in s})}
        if con == 'tracking':
            d['phases_seen'] = sorted({x[1] for x in s})
            d['passes_reached'] = sorted({x[2] for x in s})
            d['overheated'] = any(x[3] for x in s)
        else:
            d['sizes_or_levels_played'] = sorted({x[1] for x in play})
            d['progress_quarters_seen'] = sorted({x[2 if con != 'sweep' else 3] for x in play})
            d['end_states_seen'] = sorted({x[END[con]] for x in play if x[END[con]]})
            d['paused'] = any(x[-1] is True for x in play)
        out[con] = d
    return out


# where each console's game_cell keeps its end flag (survey: 1 revealing,
# 2 solved screen; sweep: 1 won, 2 lost; uplink: linked; decrypt: 1 broken,
# 2 out of tries; spectrum: the game is over)
END = {'survey': 3, 'sweep': 4, 'uplink': 3, 'decrypt': 3, 'spectrum': 3, 'frequency': 3, 'fleet': 3, 'relay': 3, 'hangar': 4, 'patience': 4, 'docking': 5}


class Checks:
    """Rules every frame must keep. frame() returns the first broken one or None."""

    SCREEN_EVERY = 30
    DEBOUNCE = {'card-count', 'given-changed', 'bad-cell', 'bad-mark', 'mark-off-board', 'solved-but-wrong', 'lit-count',
                'flag-count', 'bad-disc', 'decrypt-code', 'decrypt-row'}

    def __init__(self, mc):
        self.mc = mc
        self.late = []
        mc.pb.hook_register(0, syms_of(mc)['AfterVBlank'], self._after_vblank, None)
        self.reset()

    def _after_vblank(self, ctx):
        ly = self.mc.m[0xFF44]
        if self.mc.m[0xFF40] & 0x80 and not (144 <= ly <= 153):
            self.late.append(ly)

    def reset(self):
        self.late.clear()
        self.last_frame_byte = None
        self.frozen = 0
        self.blank = 0
        self.magic = False
        self.solved = None
        self.best = None
        self.scores = None
        self.timer = None
        self.okbad = 0
        self.pending = {}
        self.pt_table = None

    def wants_screen(self, frame):
        return frame % self.SCREEN_EVERY == 0

    def broke(self, rule, detail='', where=None):
        return {'rule': rule, 'frame': self.mc.frame - 1, 'detail': str(detail), 'where': where}

    def frame(self):
        mc = self.mc
        if mc.frame < 120:
            return None
        pc = mc.pc
        if not (pc < 0x8000 or 0xFF80 <= pc <= 0xFFFE):
            return self.broke('cpu-left-rom', hex(pc), where=hex(pc))
        if self.late:
            ly = self.late[0]
            self.late.clear()
            return self.broke('vblank-overrun', f'VBlank work ended on line {ly}', where=console(mc))
        st = rd(mc, 'wState')
        if st not in STATE_NAME:
            return self.broke('bad-state', st)
        fb = rd(mc, 'wFrame')
        if fb == self.last_frame_byte and mc.m[0xFF40] & 0x80:
            self.frozen += 1
            if self.frozen > 120:
                return self.broke('main-loop-hung', f'wFrame stuck at {fb} for 2 s', where=console(mc))
        else:
            self.frozen = 0
        self.last_frame_byte = fb
        if st == STATE['GAME'] and console(mc) is None:
            return self.broke('bad-game-bank', rd(mc, 'wGameBank'))
        magic = bytes(rd(mc, 'wMagic', i) for i in range(4)) == b'NS2!'
        if self.magic and not magic:
            return self.broke('save-magic-lost', bytes(rd(mc, 'wMagic', i) for i in range(4)))
        self.magic = self.magic or magic
        if mc.frame % 10 == 0:
            b = self.save_rules()
            if b:
                return b
        if st == STATE['GAME']:
            b = self.game_rules(console(mc))
            # a board's checks that read many bytes can see a console half way
            # through redrawing or loading (the emulator's frame can end in
            # the middle of its work): those count only when they hold for 3
            # checks running
            if b and b['rule'] in self.DEBOUNCE:
                self.pending[b['rule']] = self.pending.get(b['rule'], 0) + 1
                if self.pending[b['rule']] < 3:
                    b = None
            elif not b:
                self.pending.clear()
            if b:
                return b
        else:
            self.timer = None
        if self.wants_screen(mc.frame - 1):
            on = mc.m[0xFF40] & 0x80
            fading = st in (STATE['FADEOUT'], STATE['FADEIN']) or rd(mc, 'wFade')
            flat = on and not fading and \
                len(set(map(tuple, mc.pb.screen.ndarray[::6, ::6, :3].reshape(-1, 3).tolist()))) <= 1
            self.blank = self.blank + 1 if flat else 0
            if self.blank * self.SCREEN_EVERY > 180:
                return self.broke('blank-screen', f'state {STATE_NAME[st]}, one colour for 3 s', where=console(mc))
        return None

    def save_rules(self):
        mc = self.mc
        base = syms_of(mc)['wSolved']
        solved = [mc.m[base + i] for i in range(NUM_PUZ)]
        best = [rd16(mc, 'wBest', 2 * i) for i in range(NUM_PUZ)]
        sc = scores(mc)
        if self.solved is not None:
            for i in range(NUM_PUZ):
                if self.solved[i] and not solved[i]:
                    return self.broke('solved-lost', i, where=i)
                if self.best[i] and (best[i] == 0 or best[i] > self.best[i]):
                    return self.broke('best-got-worse', (i, self.best[i], best[i]), where=i)
            for what, (off, n) in COUNTERS.items():
                for k in range(0, n, 2 if n == 2 else 1):
                    if n == 2:
                        old, new = self.scores[off] | self.scores[off + 1] << 8, sc[off] | sc[off + 1] << 8
                    else:
                        old, new = self.scores[off + k], sc[off + k]
                    if new < old:
                        return self.broke('counter-went-down', (what, k, old, new), where=what)
            for what, (off, count, size) in BESTS_LO.items():
                for k in range(count):
                    o = off + k * size
                    old = self.scores[o] | (self.scores[o + 1] << 8 if size == 2 else 0)
                    new = sc[o] | (sc[o + 1] << 8 if size == 2 else 0)
                    if old and (new == 0 or new > old):
                        return self.broke('best-got-worse', (what, k, old, new), where=what)
            for what, (off, count, size) in BESTS_HI.items():
                if sc[off] < self.scores[off]:
                    return self.broke('best-got-worse', (what, self.scores[off], sc[off]), where=what)
            s2, o2 = scores2(mc), self.scores2
            for what, (off, n) in BITS2.items():
                for k in range(n):
                    if o2[off + k] & ~s2[off + k]:
                        return self.broke('solved-lost', (what, k), where=what)
            for what, (off, count, size) in BESTS2_LO.items():
                for k in range(count):
                    o = off + k * size
                    if size == 1:
                        old, new = o2[o], s2[o]
                    else:
                        old, new = o2[o] | o2[o + 1] << 8, s2[o] | s2[o + 1] << 8
                    if old and (new == 0 or new > old):
                        return self.broke('best-got-worse', (what, k, old, new), where=what)
            for what, (off, count) in GAINS2.items():
                for k in range(count):
                    if s2[off + k] < o2[off + k]:
                        return self.broke('best-got-worse', (what, k, o2[off + k], s2[off + k]), where=what)
            for what, off in COUNTS2.items():
                if s2[off] | s2[off + 1] << 8 < o2[off] | o2[off + 1] << 8:
                    return self.broke('counter-went-down', what, where=what)
            if s2[352] | s2[353] << 8 > s2[354] | s2[355] << 8:
                return self.broke('won-more-than-played', (s2[352:356]), where='patience')
            # nobody can clear a Hangar level in fewer pushes than its par,
            # which the level maker proved is the fewest
            for k, par in enumerate(HANGAR_PARS):
                if s2[288 + k] and s2[288 + k] < par:
                    return self.broke('beat-par', (k, s2[288 + k], par), where='hangar')
        self.solved, self.best, self.scores = solved, best, sc
        self.scores2 = scores2(mc)
        return None

    def patience_step(self, mc):
        """Every change of the Night Patience table from one finished frame
        to the next is one legal move (with the cards that then go up by
        themselves), the undo of one, or a fresh deal."""
        import patience as pt
        # only when the game's frame is done (it waits for the next VBlank):
        # one frame's work makes at most one move or one undo
        if not 0 <= mc.pc - SYMS_WAIT < 12:
            return None
        cols = tuple(tuple(rd(mc, 'wPtCol', c * 24 + i) for i in range(min(rd(mc, 'wPtLen', c), 24)))
                     for c in range(8))
        cells = tuple(rd(mc, 'wPtCell', i) for i in range(4))
        found = tuple(rd(mc, 'wPtFound', i) for i in range(4))
        now = (cols, cells, found, rd16(mc, 'wPtDeal'))
        before = getattr(self, 'pt_table', None)
        self.pt_table = now
        if before is None or before == now:
            return None

        def state(t):
            return pt.State([list(c) for c in t[0]], [None if x == 0xFF else x for x in t[1]], list(t[2]))

        def same(st, t):
            return (tuple(map(tuple, st.cols)), tuple(0xFF if x is None else x for x in st.cells),
                    tuple(st.found)) == t[:3]

        def one_move(a, b):
            for src in range(12):
                for dst in range(13):
                    st = state(a)
                    if st.count_for(src, dst) and st.move(src, dst) and same(st, b):
                        return True
            return False
        if one_move(before, now) or one_move(now, before):
            return None
        fresh = pt.State(pt.deal(now[3]))
        fresh.auto()
        if same(fresh, now):
            return None
        return self.broke('patience-illegal-change', (before[3], [len(c) for c in before[0]],
                                                      [len(c) for c in now[0]]), where='patience')

    def game_rules(self, con):
        mc = self.mc
        if con == 'survey' and rd(mc, 'wSvMode') == 1:
            W, H = rd(mc, 'wSvRec', DEFS['PZ_W']), rd(mc, 'wSvRec', DEFS['PZ_H'])
            if not (rd(mc, 'wSvCX') < W and rd(mc, 'wSvCY') < H):
                return self.broke('cursor-outside', ('survey', rd(mc, 'wSvCX'), rd(mc, 'wSvCY')), where=con)
            if rd(mc, 'wSvPuz') >= NUM_PUZ:
                return self.broke('bad-puzzle', rd(mc, 'wSvPuz'), where=con)
            if mc.frame % 10 == 0:
                cells = [rd(mc, 'wSvCell', i) for i in range(W * H)]
                if any(c > 2 for c in cells):
                    return self.broke('bad-cell', con, where=con)
                if rd(mc, 'wSvDone') == 2:
                    import puzzles
                    p = puzzles.PUZZLES[rd(mc, 'wSvPuz')]
                    if [1 if c == 1 else 0 for c in cells] != [v for r in p.solution for v in r]:
                        return self.broke('solved-but-wrong', p.name, where=con)
            # the count of right lines matches the flags (a frame's work can
            # still be running when the emulator's frame ends, so it must stay
            # wrong for 3 frames running)
            if sum(rd(mc, 'wSvRowOK', i) for i in range(24)) != rd(mc, 'wSvOKN'):
                self.okbad += 1
                if self.okbad >= 3:
                    return self.broke('ok-count', con, where=con)
            else:
                self.okbad = 0
            secs = (rd(mc, 'wSvPuz'), rd16(mc, 'wSvSecs'))
            if self.timer and self.timer[0] == secs[0] and secs[1] < self.timer[1] and secs[1] != 0:
                return self.broke('timer-went-back', (self.timer, secs), where=con)
            self.timer = secs
            return None
        self.timer = None
        if con == 'sweep' and rd(mc, 'wDsMode'):
            if not (rd(mc, 'wDsCX') < rd(mc, 'wDsW') and rd(mc, 'wDsCY') < rd(mc, 'wDsH')):
                return self.broke('cursor-outside', ('sweep', rd(mc, 'wDsCX'), rd(mc, 'wDsCY')), where=con)
            if rd(mc, 'wDsFlags') > rd(mc, 'wDsW') * rd(mc, 'wDsH'):
                return self.broke('flag-count', rd(mc, 'wDsFlags'), where=con)
        if con == 'uplink' and rd(mc, 'wUlMode'):
            if not (rd(mc, 'wUlCX') < rd(mc, 'wUlW') and rd(mc, 'wUlCY') < rd(mc, 'wUlH')):
                return self.broke('cursor-outside', ('uplink', rd(mc, 'wUlCX'), rd(mc, 'wUlCY')), where=con)
            if rd(mc, 'wUlLitN') > rd(mc, 'wUlN'):
                return self.broke('lit-count', (rd(mc, 'wUlLitN'), rd(mc, 'wUlN')), where=con)
        if con == 'decrypt' and rd(mc, 'wDcMode'):
            if rd(mc, 'wDcRow') > 10 or rd(mc, 'wDcSlot') > 3:
                return self.broke('decrypt-row', (rd(mc, 'wDcRow'), rd(mc, 'wDcSlot')), where=con)
            if any(not 1 <= rd(mc, 'wDcCode', i) <= 6 for i in range(4)):
                return self.broke('decrypt-code', [rd(mc, 'wDcCode', i) for i in range(4)], where=con)
        if con == 'spectrum' and rd(mc, 'wSpMode'):
            if not (rd(mc, 'wSpCX') < 8 and rd(mc, 'wSpCY') < 8):
                return self.broke('cursor-outside', ('spectrum', rd(mc, 'wSpCX'), rd(mc, 'wSpCY')), where=con)
            if any(rd(mc, 'wSpB', i) > 2 for i in range(64)):
                return self.broke('bad-disc', con, where=con)
        if con == 'frequency' and rd(mc, 'wFqMode'):
            if not (rd(mc, 'wFqCX') < 6 and rd(mc, 'wFqCY') < 6 and 1 <= rd(mc, 'wFqPen') <= 6):
                return self.broke('cursor-outside', ('frequency', rd(mc, 'wFqCX'), rd(mc, 'wFqCY'),
                                                     rd(mc, 'wFqPen')), where=con)
            if mc.frame % 10 == 0:
                for i in range(36):
                    v, sol = rd(mc, 'wFqCell', i), rd(mc, 'wFqSol', i)
                    if v > 6 or (sol & 0x80 and v != sol & 7):
                        return self.broke('given-changed', (i, v, sol), where=con)
                if rd(mc, 'wFqDone'):
                    if [rd(mc, 'wFqCell', i) for i in range(36)] != [rd(mc, 'wFqSol', i) & 7 for i in range(36)]:
                        return self.broke('solved-but-wrong', rd(mc, 'wFqPuz'), where=con)
        if con == 'fleet' and rd(mc, 'wFlMode'):
            n = rd(mc, 'wFlN')
            if n not in (8, 10) or not (rd(mc, 'wFlCX') < n and rd(mc, 'wFlCY') < n):
                return self.broke('cursor-outside', ('fleet', n, rd(mc, 'wFlCX'), rd(mc, 'wFlCY')), where=con)
            if mc.frame % 10 == 0:
                for i in range(144):
                    r, c = divmod(i, 12)
                    m = rd(mc, 'wFlMark', i)
                    if (r in (0, 11) or c in (0, 11) or r > n or c > n) and m:
                        return self.broke('mark-off-board', (i, m), where=con)
                    if m & 0x7C:
                        return self.broke('bad-mark', (i, m), where=con)
        if con == 'relay' and rd(mc, 'wRnMode'):
            w, h = rd(mc, 'wRnW'), rd(mc, 'wRnH')
            if not (rd(mc, 'wRnCX') < w and rd(mc, 'wRnCY') < h) or w * h > 64:
                return self.broke('cursor-outside', ('relay', w, h, rd(mc, 'wRnCX'), rd(mc, 'wRnCY')), where=con)
            if mc.frame % 10 == 0:
                towers = sum(1 for i in range(w * h) if rd(mc, 'wRnCell', i) & 0x80)
                if towers != rd(mc, 'wRnNet', 2):
                    return self.broke('given-changed', ('relay towers', towers), where=con)
                for i in range(w * h):
                    v = rd(mc, 'wRnCell', i)
                    if not v & 0x80 and (v & 0x30 == 0x30 or (v & 0x30 and not 1 <= v & 3 <= 2)):
                        return self.broke('bad-cell', ('relay', i, v), where=con)
        if con == 'docking' and rd(mc, 'wDkMode') and mc.frame % 4 == 0:
            for v in ('wDkVX', 'wDkVY'):
                sp = rd16(mc, v)
                sp = sp - 65536 if sp & 0x8000 else sp
                if abs(sp) > DEFS['DK_VMAX']:
                    return self.broke('speed-over-limit', (v, sp), where=con)
            if rd16(mc, 'wDkFuel') > 1200:
                return self.broke('bad-cell', ('docking fuel', rd16(mc, 'wDkFuel')), where=con)
            if rd(mc, 'wDkEnd') == 0 and rd(mc, 'wDkGo'):
                import docking
                a = docking.APPROACHES[rd(mc, 'wDkPuz')]
                x, y = rd(mc, 'wDkX', 1), rd(mc, 'wDkY', 1)
                for x0, y0, x1, y1 in docking.rects_px(a):
                    if x < x1 and x + 8 > x0 and y < y1 and y + 8 > y0:
                        return self.broke('flew-through-a-wall', (a['name'], x, y), where=con)
        if con == 'patience' and rd(mc, 'wPtMode') and rd(mc, 'wPtLive'):
            if rd(mc, 'wPtCX') > 7 or rd(mc, 'wPtCY') > 1:
                return self.broke('cursor-outside', ('patience', rd(mc, 'wPtCX'), rd(mc, 'wPtCY')), where=con)
            if mc.frame % 10 == 0:
                cards = []
                for c in range(8):
                    n = rd(mc, 'wPtLen', c)
                    if n > 24:
                        return self.broke('bad-cell', ('patience column', c, n), where=con)
                    cards += [rd(mc, 'wPtCol', c * 24 + i) for i in range(n)]
                cards += [x for x in (rd(mc, 'wPtCell', i) for i in range(4)) if x != 0xFF]
                for s_ in range(4):
                    f = rd(mc, 'wPtFound', s_)
                    if f > 13:
                        return self.broke('bad-cell', ('patience stack', s_, f), where=con)
                    cards += [r * 4 + s_ for r in range(f)]
                if sorted(cards) != list(range(52)):
                    return self.broke('card-count', ('patience', len(cards)), where=con)
            b = self.patience_step(mc)
            if b:
                return b
        if con == 'hangar' and rd(mc, 'wHgMode') and mc.frame % 10 == 0:
            w, h = rd(mc, 'wHgLevel', 0), rd(mc, 'wHgLevel', 1)
            px, py = rd(mc, 'wHgPX'), rd(mc, 'wHgPY')
            if not (px < w and py < h) or w * h > 80:
                return self.broke('loader-outside', (w, h, px, py), where=con)
            under = rd(mc, 'wHgCell', py * w + px)
            if under & 4 or under & 3 in (1, 3):
                return self.broke('loader-in-a-wall', (px, py, under), where=con)
            crates = sum(1 for i in range(w * h) if rd(mc, 'wHgCell', i) & 4)
            if crates != rd(mc, 'wHgLevel', 3):
                return self.broke('given-changed', ('hangar crates', crates), where=con)
            for i in range(w * h):
                v = rd(mc, 'wHgCell', i)
                if v & 4 and v & 3 in (1, 3) or v & 0xF8:
                    return self.broke('bad-cell', ('hangar', i, v), where=con)
        if con == 'tracking':
            if rd(mc, 'wTpPhase') > 4 or rd(mc, 'wTpPass') > 5:
                return self.broke('tracking-phase', (rd(mc, 'wTpPhase'), rd(mc, 'wTpPass')), where=con)
        return None


class OutOfTime(Exception):
    pass


class BotView:
    """Lets the tools/*_bot.py players drive a Machine: the calls of
    harness.Game, but every frame is recorded and goes through the checks."""

    def __init__(self, ex, out_dir, end):
        self.ex, self.mc, self.out, self.end = ex, ex.mc, out_dir, end
        self.m = self.mc.m
        self.pb = self.mc.pb
        self.SYMS = syms_of(self.mc)
        self.held = set()

    @property
    def frames(self):
        return self.mc.frame

    @property
    def state(self):
        return rd(self.mc, 'wState')

    def __getitem__(self, name):
        return rd(self.mc, name)

    def at(self, name, off):
        return rd(self.mc, name, off)

    def word(self, name, off=0):
        return rd16(self.mc, name, off)

    def bytes(self, name, n, off=0):
        return [rd(self.mc, name, off + i) for i in range(n)]

    def tick(self, n=1):
        for _ in range(n):
            if self.mc.frame >= self.end:
                raise OutOfTime()
            self.mc.step(render=self.ex.checks.wants_screen(self.mc.frame))
            self.ex.after_frame(self.out)
            if rd(self.mc, 'wState') != STATE['GAME']:
                raise OutOfTime()       # the game was left; the bot has nothing to play

    def hold(self, b):
        self.held.add(b)
        self.mc.set(mask_of(self.held))

    def let_go(self, b=None):
        if b:
            self.held.discard(b)
        else:
            self.held.clear()
        self.mc.set(mask_of(self.held))

    def press(self, b, frames=3, after=3):
        self.hold(b)
        self.tick(frames)
        self.let_go(b)
        self.tick(after)


def survey_board_is_honest(g):
    """True when every filled cell and X on the board agrees with the picture
    (so a bot that gets stuck there means the clues on screen are wrong)."""
    import puzzles
    p = puzzles.PUZZLES[g['wSvPuz']]
    want = [v for r in p.solution for v in r]
    cells = g.bytes('wSvCell', len(want))
    return all(not (c == 1 and w == 0) and not (c == 2 and w == 1) for c, w in zip(cells, want))


def frequency_board_is_honest(g):
    """True when every channel on the board agrees with the answer."""
    return all(g.at('wFqCell', i) in (0, g.at('wFqSol', i) & 7) for i in range(36))


class Policy:
    """How the explorer plays a burst: most bursts on a console in play are
    that console's bot (a careful or a careless one, fast or slow); the rest
    are a masher holding random buttons."""

    def __init__(self, rng):
        self.rng = rng
        self.reset()

    def reset(self):
        self.left = 0
        self.mask = 0
        self.kind = 'bot' if self.rng.random() < 0.65 else 'masher'

    def drive(self, ex, end, out_dir):
        mc = ex.mc
        if self.kind != 'bot' or rd(mc, 'wState') != STATE['GAME']:
            return False
        con = console(mc)
        g = BotView(ex, out_dir, end)
        r = random.Random(self.rng.randrange(1 << 30))
        try:
            if con == 'survey':
                if rd(mc, 'wSvMode') != 1 or rd(mc, 'wSvDone') or rd(mc, 'wSvPause'):
                    return False
                import survey_bot
                bot = survey_bot.Bot(think=r.choice(((2, 4), (6, 20))), careless=r.choice((0, 0, 0.1)),
                                     cross=r.random() < 0.7, seed=r.randrange(1000))
                honest = survey_board_is_honest(g)
                got = survey_bot.solve(g, bot)
                if got is None and honest and mc.frame < end - 5 and not g['wSvDone']:
                    ex.on_broken(ex.checks.broke('survey-bot-stuck', f'puzzle {g["wSvPuz"]}', where=g['wSvPuz']),
                                 out_dir)
                    return True
            elif con == 'sweep':
                if rd(mc, 'wDsMode') == 0 or rd(mc, 'wDsEnd') or rd(mc, 'wDsPause'):
                    return False
                import sweep_bot
                sweep_bot.play(g, rng=r, think=r.choice((1, 2, 6)), limit=end - mc.frame)
            elif con == 'uplink':
                if rd(mc, 'wUlMode') == 0 or rd(mc, 'wUlDone') or rd(mc, 'wUlPause'):
                    return False
                import uplink_bot
                uplink_bot.play(g, think=r.choice((1, 2, 6)), limit=end - mc.frame)
            elif con == 'decrypt':
                if rd(mc, 'wDcMode') == 0 or rd(mc, 'wDcEnd') or rd(mc, 'wDcPause'):
                    return False
                import decrypt_bot
                decrypt_bot.play(g, rng=r, think=r.choice((1, 3, 8)))
            elif con == 'spectrum':
                if rd(mc, 'wSpMode') == 0 or rd(mc, 'wSpEnd') or rd(mc, 'wSpPause'):
                    return False
                import spectrum_bot
                try:
                    spectrum_bot.play(g, style=r.choice(('random', 'greedy', 'corners')), rng=r,
                                      limit=end - mc.frame)
                except AssertionError as e:
                    ex.on_broken(ex.checks.broke('spectrum-wrong-flips', e, where='spectrum'), out_dir)
                    return True
            elif con == 'frequency':
                if rd(mc, 'wFqMode') != 1 or rd(mc, 'wFqDone') or rd(mc, 'wFqPause'):
                    return False
                import frequency_bot
                got = frequency_bot.solve(g, think=r.choice((1, 3, 8)), careless=r.choice((0, 0.1)), rng=r)
                if got is None and mc.frame < end - 5 and not g['wFqDone'] \
                        and frequency_bot.read_screen(g)[0] is not None:
                    grid, even = frequency_bot.read_screen(g)
                    import channels
                    if channels.logic(grid, even, 2)[0] is None and frequency_board_is_honest(g):
                        ex.on_broken(ex.checks.broke('frequency-bot-stuck', f'plan {g["wFqPuz"]}',
                                                     where=g['wFqPuz']), out_dir)
                        return True
            elif con == 'fleet':
                if rd(mc, 'wFlMode') != 1 or rd(mc, 'wFlDone') or rd(mc, 'wFlPause'):
                    return False
                import fleet_bot
                honest = all(not (rd(mc, 'wFlMark', i) & 3) or rd(mc, 'wFlMark', i) & 0x80 for i in range(144))
                got = fleet_bot.solve(g, think=r.choice((1, 3, 8)), tidy=r.random() < 0.5,
                                      careless=r.choice((0, 0.1)), rng=r)
                if got is None and honest and mc.frame < end - 5 and not g['wFlDone']:
                    ex.on_broken(ex.checks.broke('fleet-bot-stuck', f'sky {g["wFlPuz"]}', where=g['wFlPuz']),
                                 out_dir)
                    return True
            elif con == 'relay':
                if rd(mc, 'wRnMode') != 1 or rd(mc, 'wRnDone') or rd(mc, 'wRnPause'):
                    return False
                import relay_bot
                honest = not any(rd(mc, 'wRnCell', i) & 0x30 and not rd(mc, 'wRnCell', i) & 0x80
                                 for i in range(64))
                got = relay_bot.solve(g, think=r.choice((1, 3, 8)), careless=r.choice((0, 0.1)), rng=r)
                if got is None and honest and mc.frame < end - 5 and not g['wRnDone']:
                    ex.on_broken(ex.checks.broke('relay-bot-stuck', f'network {g["wRnPuz"]}',
                                                 where=g['wRnPuz']), out_dir)
                    return True
            elif con == 'docking':
                if rd(mc, 'wDkMode') != 1 or rd(mc, 'wDkEnd') or rd(mc, 'wDkPause') or rd(mc, 'wDkGo'):
                    return False
                import docking
                import docking_bot
                lag = r.choice((0, 4, 8, 12))
                end, fuel = docking_bot.fly(g, lag=lag, limit=min(3600, max(1, end - mc.frame - 5)))
                if end:
                    s_ = docking.Ship(docking.APPROACHES[g['wDkPuz']])
                    for k in g.dk_keys:
                        s_.step(k)
                    if (s_.end, s_.fuel) != (end, fuel):
                        ex.on_broken(ex.checks.broke('docking-physics-differ', (g['wDkPuz'], end, s_.end),
                                                     where=g['wDkPuz']), out_dir)
                        return True
            elif con == 'patience':
                if rd(mc, 'wPtMode') != 1 or not rd(mc, 'wPtLive') or rd(mc, 'wPtDone') or rd(mc, 'wPtPause'):
                    return False
                import patience_bot
                if rd(mc, 'wPtSel') != 0xFF:
                    g.press('b', 2, 2)
                got = patience_bot.solve(g, think=r.choice((1, 3, 6)), fidget=r.choice((0, 0.2)), rng=r,
                                         budget=15000)
            elif con == 'hangar':
                if rd(mc, 'wHgMode') != 1 or rd(mc, 'wHgDone') or rd(mc, 'wHgPause'):
                    return False
                import hangar_bot
                got = hangar_bot.solve(g, think=r.choice((1, 3, 8)), wander=r.choice((0, 0.2)), rng=r)
                if got is None and mc.frame < end - 5 and not g['wHgDone']:
                    # the bot plans from where the crates are now, so a level
                    # it can't clear has a crate stuck in a corner: undo all
                    for _ in range(min(g.word('wHgHistN'), 400)):
                        g.press('b', 2, 2)
                    floor, pads, crates, player = hangar_bot.read_screen(g)
                    if hangar_bot.plan(floor, pads, crates, player) is None:
                        ex.on_broken(ex.checks.broke('hangar-undo-stuck', f'level {g["wHgPuz"]}',
                                                     where=g['wHgPuz']), out_dir)
                        return True
            elif con == 'tracking':
                import tracking_bot
                tracking_bot.play_shift(g, lag=r.choice((6, 12, 20, 30)), limit=end - mc.frame)
            else:
                return False
        except OutOfTime:
            pass
        g.let_go()
        return True

    def next(self, mc):
        if self.left <= 0:
            r = self.rng
            self.left = r.choice((3, 4, 6, 10, 30, 60))
            x = r.random()
            if x < 0.45:
                m = BIT[r.choice(('a', 'b'))]
            elif x < 0.8:
                m = BIT[r.choice(('up', 'down', 'left', 'right'))]
            elif x < 0.86:
                m, self.left = BIT['start'], r.choice((3, 3, 3, 40))
            elif x < 0.9:
                m = BIT['select']
            elif x < 0.95:
                m = BIT[r.choice(('a', 'b'))] | BIT[r.choice(('left', 'right', 'up', 'down'))]
            else:
                m = 0
            self.mask = m
        self.left -= 1
        return self.mask


ADAPTER = sys.modules[__name__]

if __name__ == '__main__':
    main(ADAPTER)
