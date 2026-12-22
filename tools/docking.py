"""docking.py - the approaches of Docking, its physics, and a pilot.

The capsule drifts: each frame a held direction adds a little speed that way
and burns a unit of fuel; nothing slows it down but thrust the other way.
Some approaches have a current (a steady push). To dock, the capsule must sit
wholly inside the docking box in front of the port, slower than the safe
speed on both axes. Touching the station or debris, or coming into the box
too fast, is a crash; leaving the screen is drifting away.

The numbers are the cartridge's exactly (8.8 fixed point, the same order of
steps), so simulate() here and the game agree frame for frame. pilot()
flies an approach the way the on-cartridge bot does, reading only what the
screen shows (the capsule's pixel and the speed readout), with an optional
reaction lag; check() proves every approach can be docked with the fuel it
is given.

    python3 tools/docking.py           # fly every approach
"""

ACC = 6             # speed added per frame of thrust (1/256 px per frame)
VMAX = 640          # the most speed on an axis
SAFE = 80           # docking speed limit on each axis (shown as 5 on the readout)
SHOW = 16           # the readout shows speed / 16
PLAY = (0, 8, 160, 136)   # the playfield in pixels: x0, y0, x1, y1 (rows 1-16)

# Each approach, in tiles (8 px) on the 20x16 playfield (row 0 is the HUD).
# station / debris: rectangles (x, y, w, h); port: the side the capsule
# comes in from and the docking box (x, y) of 2x2 tiles; start: pixels;
# vel: starting speed; cur: the current (1/256 px per frame, every 4th frame);
# fuel: frames of thrust; route: waypoints for the pilot (pixels).
APPROACHES = [
    dict(name='FIRST LIGHT', station=[(15, 5, 4, 7)], debris=[], dock=(13, 7), start=(16, 60),
         vel=(0, 0), cur=(0, 0), route=[], fuel=210),
    dict(name='DRIFTING IN', station=[(15, 5, 4, 7)], debris=[], dock=(13, 7), start=(20, 24),
         vel=(90, 30), cur=(0, 0), route=[], fuel=300),
    dict(name='TOP PORT', station=[(8, 9, 6, 6)], debris=[], dock=(10, 7), start=(16, 100),
         vel=(0, 0), cur=(0, 0), route=[(40, 32)], fuel=540),
    dict(name='SCATTER', station=[(15, 4, 4, 9)], debris=[(7, 3, 2, 2), (9, 9, 2, 3), (5, 12, 3, 2)],
         dock=(13, 7), start=(12, 24), vel=(0, 0), cur=(0, 0), route=[(52, 60)], fuel=500),
    dict(name='THE GAP', station=[(16, 3, 3, 11)], debris=[(8, 1, 2, 6), (8, 9, 2, 7)],
         dock=(14, 7), start=(16, 28), vel=(0, 0), cur=(0, 0), route=[(48, 64), (96, 64)], fuel=530),
    dict(name='CROSSWIND', station=[(15, 5, 4, 7)], debris=[(9, 2, 2, 3)], dock=(13, 7), start=(16, 100),
         vel=(0, 0), cur=(0, -2), route=[(60, 80)], fuel=520),
    dict(name='THE SLOT', station=[(14, 3, 5, 4), (14, 10, 5, 4), (18, 7, 1, 3)], debris=[],
         dock=(15, 7), start=(16, 64), vel=(0, 0), cur=(0, 0), route=[(80, 64)], fuel=390),
    dict(name='SHORT TANKS', station=[(15, 5, 4, 7)], debris=[(8, 6, 2, 4)], dock=(13, 7), start=(16, 24),
         vel=(40, 0), cur=(0, 0), route=[(80, 32)], fuel=330),
    dict(name='UNDERTOW', station=[(6, 12, 8, 3)], debris=[(3, 5, 3, 2), (12, 7, 2, 2)], dock=(9, 10),
         start=(140, 16), vel=(0, 0), cur=(0, 3), route=[(84, 40)], fuel=550),
    dict(name='LONG WAY HOME', station=[(16, 9, 3, 6)], debris=[(5, 6, 2, 10), (11, 1, 2, 9)],
         dock=(16, 7), start=(16, 112), vel=(0, 0), cur=(2, 0),
         route=[(24, 30), (68, 30), (68, 96), (116, 96), (116, 58)],
         fuel=1200),
]


def rects_px(a):
    """Every solid rectangle of an approach in pixels: (x0, y0, x1, y1), end exclusive."""
    out = []
    for x, y, w, h in a['station'] + a['debris']:
        out.append((x * 8, 8 + y * 8, (x + w) * 8, 8 + (y + h) * 8))
    return out


def dock_px(a):
    x, y = a['dock']
    return x * 8, 8 + y * 8, x * 8 + 16, 8 + y * 8 + 16


def s16(v):
    return v - 65536 if v & 0x8000 else v


class Ship:
    def __init__(self, a):
        self.a = a
        self.x = a['start'][0] << 8
        self.y = (a['start'][1] + 8) << 8
        self.vx, self.vy = a['vel']
        self.fuel = a['fuel']
        self.frame = 0
        self.end = None         # 'docked', 'crashed', 'too fast', 'drifted'
        self.started = False    # nothing moves until a thruster first fires
        self.solid = rects_px(a)
        self.box = dock_px(a)

    def px(self):
        return self.x >> 8, self.y >> 8

    def shown(self):
        """What the screen shows: the pixel and the speed readout."""
        return self.x >> 8, self.y >> 8, tshow(self.vx), tshow(self.vy)

    def step(self, keys):
        """One frame with keys (a set of 'left', 'right', 'up', 'down')."""
        if self.end:
            return
        if not self.started:
            if not keys:
                return
            self.started = True
        self.frame += 1
        if self.fuel:
            for d, axis, sgn in (('right', 'x', 1), ('left', 'x', -1), ('down', 'y', 1), ('up', 'y', -1)):
                if d in keys and self.fuel:
                    if axis == 'x':
                        self.vx += sgn * ACC
                    else:
                        self.vy += sgn * ACC
                    self.fuel -= 1
        if self.frame % 4 == 0:
            self.vx += self.a['cur'][0]
            self.vy += self.a['cur'][1]
        self.vx = max(-VMAX, min(VMAX, self.vx))
        self.vy = max(-VMAX, min(VMAX, self.vy))
        self.x = (self.x + self.vx) & 0xFFFF
        self.y = (self.y + self.vy) & 0xFFFF
        x, y = self.px()
        if not (PLAY[0] <= x <= PLAY[2] - 8 and PLAY[1] <= y <= PLAY[3] - 8):
            self.end = 'drifted'
            return
        for x0, y0, x1, y1 in self.solid:
            if x < x1 and x + 8 > x0 and y < y1 and y + 8 > y0:
                self.end = 'crashed'
                return
        bx0, by0, bx1, by1 = self.box
        if bx0 <= x and x + 8 <= bx1 and by0 <= y and y + 8 <= by1:
            if abs(self.vx) <= SAFE and abs(self.vy) <= SAFE:
                self.end = 'docked'
            elif abs(self.vx) > SAFE + 64 or abs(self.vy) > SAFE + 64:
                self.end = 'too fast'


def tshow(v):
    """The readout: speed / 16, towards zero."""
    return v // SHOW if v >= 0 else -((-v) // SHOW)


def bar(a, fuel):
    """Fuel left as the 80-pixel bar shows it."""
    per = a['fuel'] // 80 + (1 if a['fuel'] % 80 else 0)
    return min(80, (fuel + per - 1) // per)


def stars(a, fuel):
    b = bar(a, fuel)
    return 3 if b >= 48 else 2 if b >= 24 else 1


class Pilot:
    """Flies by the screen: a target speed toward the next waypoint (slower
    near the dock), thrust when the readout is off it. lag: frames between
    seeing and acting."""

    def __init__(self, a, lag=0, care=1.0):
        self.a = a
        self.lag = lag
        self.care = care
        bx0, by0, _, _ = dock_px(a)
        self.points = [(px, py + 8) for px, py in a['route']] + [(bx0 + 4, by0 + 4)]
        self.seen = []

    def keys(self, shown):
        self.seen.append(shown)
        x, y, vx, vy = self.seen[max(0, len(self.seen) - 1 - self.lag)]
        # estimate where we are now from what we saw (speed is per frame / 16)
        x += vx * self.lag / 16
        y += vy * self.lag / 16
        while len(self.points) > 1 and abs(self.points[0][0] - x) < 6 and abs(self.points[0][1] - y) < 6:
            self.points.pop(0)
        tx, ty = self.points[0]
        last = len(self.points) == 1
        keys = set()
        for d, err, v, neg, pos in (('x', tx - x, vx, 'left', 'right'), ('y', ty - y, vy, 'up', 'down')):
            top = 4 if last and abs(err) < 24 else 14 * self.care
            want = max(-top, min(top, err / 3))
            if last and abs(err) < 2:
                want = 0
            if v < want - 0.5:
                keys.add(pos)
            elif v > want + 0.5:
                keys.add(neg)
        return keys


def fly(a, lag=0, care=1.0, limit=3600):
    s = Ship(a)
    p = Pilot(a, lag, care)
    n = 0
    while not s.end and n < limit:
        s.step(p.keys(s.shown()))
        n += 1
    return s


def check():
    bad = 0
    for i, a in enumerate(APPROACHES):
        s = fly(a)
        ok = s.end == 'docked'
        bad += not ok
        print(f"{i + 1:2} {a['name']:14} {s.end or 'timed out':9} {s.frame:5} frames, "
              f"fuel left {s.fuel}/{a['fuel']} ({stars(a, s.fuel) if ok else 0} stars)")
    return bad


if __name__ == '__main__':
    print(f'{len(APPROACHES)} approaches, {check()} not docked')
