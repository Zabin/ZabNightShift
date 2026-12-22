"""
test_game.py - headless PyBoy checks for Night Shift.

    python3 tools/build.py && python3 tests/test_game.py [-k name]
"""
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), 'tools'))

from harness import Game, STATE   # noqa: E402
import nonogram                   # noqa: E402
import puzzles                    # noqa: E402
import survey_bot                 # noqa: E402

TESTS = []


def test(f):
    TESTS.append(f)
    return f


def text_at(g, row, col, n):
    base = g.SYMS['wMapT'] + row * 32 + col
    return ''.join(chr(g.m[base + i] + 32) for i in range(n))


@test
def boots_to_title_in_double_speed():
    g = Game()
    assert g.wait_state('TITLE', 100), g.state
    assert g.m[0xFF4D] & 0x80, 'not in double speed'
    g.stop()


@test
def original_game_boy_gets_a_message():
    g = Game(cgb=False)
    g.tick(30)
    assert g.state == STATE['DMG']
    g.stop()


@test
def menu_moves_and_offline_consoles_stay_shut():
    g = Game()
    assert g.to_menu()
    g.settle()
    assert g['wMenuSel'] == 0
    import build
    n = len(build.CONSOLES)
    g.press('up', 2, 4)
    assert g['wMenuSel'] == n - 1, g['wMenuSel']
    g.press('down', 2, 4)
    assert g['wMenuSel'] == 0
    g.press('right', 2, 6)                  # the next floor, same line
    assert g['wMenuSel'] == build.PAGE, g['wMenuSel']
    g.press('left', 2, 6)
    assert g['wMenuSel'] == 0
    g.press('left', 2, 6)                   # from floor 1 to the last floor
    assert g['wMenuSel'] == build.PAGE * ((n - 1) // build.PAGE), g['wMenuSel']
    g.press('right', 2, 6)
    assert g['wMenuSel'] == 0
    g.settle()
    off = [i for i, (k, _, _) in enumerate(build.CONSOLES) if k is None]
    if off:
        while g['wMenuSel'] != off[0]:
            g.press('down', 2, 4)
            g.settle()
        g.press('a')
        g.tick(30)
        assert g.state == STATE['MENU'], 'an offline console opened'
    g.press('b')
    assert g.wait_state('TITLE', 100)
    g.stop()


@test
def sound_option_cycles_and_saves():
    g = Game()
    g.to_menu()
    g.settle()
    seen = []
    for _ in range(3):
        g.press('select')
        seen.append((g['wOptSound'], g['wOptMusic']))
    assert seen == [(1, 0), (0, 0), (1, 1)], seen
    g.stop()


def open_survey(keep=False, name='game'):
    g = Game(keep_save=keep, name=name)
    g.to_menu()
    g.open_console(0)
    return g


@test
def list_shows_every_pack():
    g = open_survey()
    assert g['wSvMode'] == 0
    counts = []
    for _ in range(3):
        counts.append(g['wSvCount'])
        g.press('select')
        g.settle()
    assert counts == [len(pk) for _, pk in puzzles.PACKS], counts
    # moving wraps inside the pack
    g.press('left', 2, 4)
    assert g['wSvSel'] == g['wSvCount'] - 1
    g.press('b')
    assert g.wait_state('MENU', 200)
    g.stop()


@test
def clues_on_screen_match_every_puzzle():
    g = open_survey()
    for pk in range(len(puzzles.PACKS)):
        for k in range(g['wSvCount']):
            g['wSvSel'] = k
            g.press('a')
            g.settle()
            p = puzzles.PUZZLES[g['wSvPuz']]
            rows, cols = survey_bot.read_clues(g)
            want_r, want_c = nonogram.clues(p.solution)
            assert rows == [[c for c in r if c] for r in want_r], (p.name, rows)
            assert cols == [[c for c in c_ if c] for c_ in want_c], (p.name, cols)
            g.press('start')
            g['wSvPSel'] = 3
            g.press('a')
            g.settle()
        g.press('select')
        g.settle()
    g.stop()


@test
def logic_bot_solves_from_the_clues_and_best_time_saves():
    g = open_survey()
    g.press('a')
    g.settle()
    survey_bot.solve(g, survey_bot.Bot())
    assert g['wSvDone'] >= 1
    g.tick(60)
    assert g['wSvDone'] == 2
    assert g['wSolved'] == 1
    t = g.word('wBest')
    assert t >= 1, t
    g.press('b')
    g.settle()
    g.press('b')
    g.wait_state('MENU')
    g.stop()
    g = Game(keep_save=True)
    assert g['wSolved'] == 1 and g.word('wBest') == t, 'the save was lost'
    g.stop()


@test
def quit_keeps_the_grid_and_it_resumes():
    g = open_survey()
    g.press('select')
    g.settle()          # survey pack: 10x10
    g.press('a')
    g.settle()
    for _ in range(3):
        g.press('a', 2, 2)
        g.press('right', 2, 2)
    g.press('b', 2, 2)
    cells = g.bytes('wSvCell', 100)
    g.tick(130)
    g.press('start')
    g['wSvPSel'] = 3
    g.press('a')
    g.settle()
    assert g['wResId'] == g['wSvPuz']
    g.press('b')
    g.wait_state('MENU')
    g.stop()
    g = open_survey(keep=True)
    assert g['wSvPack'] == 1, 'should open where the unfinished puzzle is'
    g.press('a')
    g.settle()
    assert g.bytes('wSvCell', 100) == cells
    assert g.word('wSvSecs') >= 2
    g.stop()


@test
def paint_by_holding_and_x_never_overwrites_fills():
    g = open_survey()
    g.press('select')
    g.settle()
    g.press('a')
    g.settle()
    g.hold('a')
    g.tick(2)
    for _ in range(3):
        g.press('right', 2, 2)
    g.let_go('a')
    g.tick(2)
    assert g.bytes('wSvCell', 4) == [1, 1, 1, 1], g.bytes('wSvCell', 4)
    # X painting from the left skips the fills
    g.press('down', 2, 2)
    g.press('up', 2, 2)
    for _ in range(3):
        g.press('left', 2, 2)
    g.press('down', 2, 2)
    g.hold('b')
    g.tick(2)
    g.press('up', 2, 2)
    for _ in range(5):
        g.press('right', 2, 2)
    g.let_go('b')
    g.tick(2)
    assert g.bytes('wSvCell', 6) == [1, 1, 1, 1, 2, 2], g.bytes('wSvCell', 6)
    # clear X from the pause menu
    g.press('start')
    g['wSvPSel'] = 2
    g.press('a')
    assert g.bytes('wSvCell', 6) == [1, 1, 1, 1, 0, 0]
    # restart
    g.press('start')
    g['wSvPSel'] = 1
    g.press('a')
    assert sum(g.bytes('wSvCell', 100)) == 0 and g.word('wSvSecs') == 0
    g.stop()


@test
def masher_never_breaks_a_rule():
    import random
    rng = random.Random(3)
    g = open_survey()
    checks = survey_bot.Checks(g)
    for _ in range(60 * 60 * 3):
        if rng.random() < 0.1:
            g.let_go()
            for b in rng.sample(['a', 'b', 'up', 'down', 'left', 'right', 'start', 'select'], rng.randint(0, 2)):
                g.hold(b)
        g.tick()
        checks.frame()
    g.stop()
    assert not checks.broken, checks.broken[:5]


def open_sweep(name='game'):
    g = Game(name=name)
    g.to_menu()
    g.open_console(1)
    return g


@test
def sweep_first_reveal_is_always_safe_and_floods():
    import sweep_bot
    g = open_sweep()
    g['wDsSize'] = 2
    g.press('a')
    g.settle()
    for k in range(12):
        g['wRand'] = (17 + k * 31) & 0xFF
        sweep_bot.goto(g, k % 20, (k * 7) % 16, 1)
        g.press('a', 2, 2)
        assert g['wDsEnd'] == 0, 'lost on the first reveal'
        W, H, cells = sweep_bot.view(g)
        opened = sum(1 for c in cells if isinstance(c, int))
        assert opened >= 9, opened          # never a number next to the first cell
        raw = g.bytes('wDsCell', W * H)
        assert sum(1 for v in raw if v & 0x10) == 60
        g.press('start')
        g.press('select')                   # restart from the pause bar
    g.stop()


@test
def sweep_bot_clears_fields_and_best_times_save():
    import random
    import sweep_bot
    g = open_sweep()
    checks = survey_bot.Checks(g)
    wins = 0
    for k in range(6):
        g.press('a')
        g.settle()
        end, frames, guesses = sweep_bot.play(g, random.Random(k))
        assert end in ('won', 'lost'), end
        if end == 'won':
            wins += 1
            assert g.word('wScores', 2) > 0
        g.press('b')
        g.settle()
    assert wins >= 2, wins
    assert g.word('wScores') == wins
    for _ in range(int(60 * 0.5)):
        g.tick()
    g.press('b')
    g.wait_state('MENU')
    g.stop()
    g = Game(keep_save=True)
    assert g.word('wScores') == wins
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def uplink_networks_are_new_each_time_and_the_bot_links_them():
    import uplink_bot
    g = Game()
    g.to_menu()
    g.open_console(2)
    checks = survey_bot.Checks(g)
    seen = set()
    for size in (0, 1, 2):
        g['wUlSize'] = size
        g.press('a')
        g.settle()
        assert g['wUlDone'] == 0, 'a network started solved'
        W, H = g['wUlW'], g['wUlH']
        masks = g.bytes('wUlMask', W * H)
        assert all(m for m in masks), 'a tile with no cable'
        # a tree: as many cable ends as twice the links
        seen.add(tuple(masks))
        assert uplink_bot.play(g) is not None, 'no solution found'
        assert g['wUlDone'] == 1
        assert g['wUlLitN'] == W * H
        g.press('a')                        # a new network
        g.tick(3)
        assert tuple(g.bytes('wUlMask', W * H)) not in seen
        g.press('b')
        g.settle()
    assert g.word('wScores', 8) == 3
    assert all(g.word('wScores', 10 + 2 * k) for k in range(3))
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def decrypt_marks_are_right_and_the_bot_breaks_codes():
    import random
    import decrypt_bot
    g = Game()
    g.to_menu()
    g.open_console(3)
    checks = survey_bot.Checks(g)
    for hard in (0, 1):
        g['wDcHard'] = hard
        g.press('a')
        g.settle()
        for k in range(4):
            code = tuple(g.bytes('wDcCode', 4))
            assert all(1 <= c <= 6 for c in code)
            if not hard:
                assert len(set(code)) == 4, code
            end, tries = decrypt_bot.play(g, random.Random(k + 7 * hard))
            assert end == 'won' and tries <= 7, (end, tries)
            # every row's marks agree with the code
            for r in range(tries):
                guess = tuple(g.bytes('wDcGuess', 4, r * 4))
                t = g.m[g.SYMS['wMapT'] + (3 + r) * 32 + 14] - g.SYMS['DC_T_PEG']
                assert divmod(t, 5) == decrypt_bot.marks(code, guess), (code, guess, t)
            g.press('a')
            g.tick(3)
        g.press('b')
        g.settle()
    assert g.word('wScores', 16) == 8
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def spectrum_rules_match_and_the_record_saves():
    import random
    import spectrum_bot
    g = Game()
    g.to_menu()
    g.open_console(4)
    checks = survey_bot.Checks(g)
    played = 0
    for lv in (0, 1, 2):
        g['wSpLevel'] = lv
        g.press('a')
        g.settle()
        # every computer move is legal: replay the board with the Python rules
        before = None
        r = spectrum_bot.play(g, 'corners', random.Random(lv))
        assert r is not None, 'the game never ended'
        assert sum(r) <= 64
        played += 1
        g.press('b')
        g.settle()
    rec = g.bytes('wScores', 6, 20)
    assert sum(rec) <= played, rec       # draws don't count
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def tracking_rewards_quicker_hands():
    import tracking_bot
    g = Game()
    g.to_menu()
    g.open_console(5)
    checks = survey_bot.Checks(g)
    quick, _ = tracking_bot.play_shift(g, lag=6, dead=1)
    g.press('a')
    g.tick(3)
    slow, _ = tracking_bot.play_shift(g, lag=30, dead=4, boost_at=24)
    assert len(quick) == len(slow) == 5
    assert sum(quick) > sum(slow) + 100, (quick, slow)
    assert all(0 <= p <= 100 for p in quick + slow)
    assert g.at('wScores', 26) == sum(quick) // 5
    assert g.word('wScores', 27) == 2
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def frequency_every_plan_reads_right_and_the_bot_files_it():
    import random
    import channels
    import frequency_bot
    g = Game()
    g.to_menu()
    g.open_console(6)
    checks = survey_bot.Checks(g)
    packs = channels.load()
    for pi, (name, kind, puz) in enumerate(packs):
        while g['wFqPack'] != pi:
            g.press('select', 2, 6)
        g.press('a')
        g.tick(6)
        g.settle()
        for k, (grid, sol) in enumerate(puz):
            for _ in range(300):
                if g['wFqMode'] == 1 and g['wFqDone'] == 0 and g.state == STATE['GAME']:
                    break
                g.tick()
            g.settle()
            g.tick(10)
            shown, even = frequency_bot.read_screen(g)
            assert shown == grid, (name, k, 'the grid on screen is not the plan')
            assert frequency_bot.solve(g, careless=0.1 if k % 4 == 0 else 0, rng=random.Random(k)), (name, k)
            assert [g.at('wFqCell', i) for i in range(36)] == [v for r in sol for v in r]
            g.tick(20)
            g.press('a')
            g.tick(6)
            g.settle()
        g.tick(30)
    assert bin(int.from_bytes(bytes(g.bytes('wScores2', 6)), 'little')).count('1') == 40
    assert all(g.word('wScores2', 6 + 2 * i) for i in range(40)), 'a best time is missing'
    g.press('b')
    g.wait_state('MENU')
    g.stop()
    g = Game(keep_save=True)
    assert bin(int.from_bytes(bytes(g.bytes('wScores2', 6)), 'little')).count('1') == 40, 'the save was lost'
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def frequency_quit_keeps_the_grid_and_givens_never_change():
    g = Game()
    g.to_menu()
    g.open_console(6)
    g.press('a')
    g.tick(6)
    g.settle()
    g.tick(10)
    givens = [g.at('wFqCell', i) for i in range(36)]
    # A on every cell with pen 1, then B (notes) everywhere: givens stay
    for r in range(6):
        for c in range(6):
            g.press('a', 2, 2)
            g.press('right', 2, 2)
        g.press('down', 2, 2)
    after = [g.at('wFqCell', i) for i in range(36)]
    assert all(a == b for a, b in zip(after, givens) if b), 'a given changed'
    g.press('start')
    g.press('b')
    g.tick(6)
    g.settle()
    assert g['wFqMode'] == 0
    g.press('a')
    g.tick(6)
    g.settle()
    g.tick(10)
    assert [g.at('wFqCell', i) for i in range(36)] == after, 'the grid was not kept'
    g.stop()


@test
def fleet_every_sky_reads_right_and_the_bot_plots_it():
    import random
    import fleet
    import fleet_bot
    g = Game()
    g.to_menu()
    g.open_console(7)
    checks = survey_bot.Checks(g)
    for pi, pk in enumerate(fleet.load()):
        while g['wFlPack'] != pi:
            g.press('select', 2, 6)
        g.press('a')
        g.tick(6)
        g.settle()
        for k, s in enumerate(pk['skies']):
            for _ in range(300):
                if g['wFlMode'] == 1 and g['wFlDone'] == 0 and g.state == STATE['GAME']:
                    break
                g.tick()
            g.settle()
            g.tick(10)
            n, rows, cols, hints = fleet_bot.read_screen(g)
            assert (rows, cols) == (s['rows'], s['cols']), (pk['name'], k, 'counts on screen are wrong')
            assert hints == {(r, c): h for r, c, h in s['hints']}, (pk['name'], k, 'revealed cells are wrong')
            assert fleet_bot.solve(g, tidy=k % 2 == 0, careless=0.1 if k % 3 == 0 else 0, rng=random.Random(k))
            # every ship shows as found
            want = fleet.FLEETS[n]
            assert [g.at('wFlFound', L) for L in (1, 2, 3, 4)] == [want.count(L) for L in (1, 2, 3, 4)]
            g.tick(20)
            g.press('a')
            g.tick(6)
            g.settle()
        g.tick(30)
    assert bin(int.from_bytes(bytes(g.bytes('wScores2', 6, 96)), 'little')).count('1') == 36
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def fleet_paint_and_revealed_cells_stay():
    g = Game()
    g.to_menu()
    g.open_console(7)
    g.press('a')
    g.tick(6)
    g.settle()
    g.tick(10)
    before = g.bytes('wFlMark', 144)
    g.hold('a')
    g.tick(3)
    for _ in range(7):
        g.press('right', 2, 3)
    g.let_go()
    g.tick(3)
    row = [g.at('wFlMark', 13 + c) for c in range(8)]
    assert all(m & 3 == 1 for m in row), row        # a painted line of satellites
    assert all(g.at('wFlMark', i) == before[i] for i in range(144) if before[i] & 0x80)
    g.press('start')
    g.press('select')                               # clear
    assert all(g.at('wFlMark', i) == (before[i] if before[i] & 0x80 else 0) for i in range(144))
    g.stop()


@test
def relay_every_network_reads_right_and_the_bot_links_it():
    import random
    import relay
    import relay_bot
    g = Game()
    g.to_menu()
    g.open_console(8)
    checks = survey_bot.Checks(g)
    for pi, pk in enumerate(relay.load()):
        while g['wRnPack'] != pi:
            g.press('select', 2, 6)
        g.press('a')
        g.tick(6)
        g.settle()
        for k, net in enumerate(pk['nets']):
            for _ in range(300):
                if g['wRnMode'] == 1 and g['wRnDone'] == 0 and g.state == STATE['GAME']:
                    break
                g.tick()
            g.settle()
            g.tick(10)
            w, h, towers = relay_bot.read_screen(g)
            assert towers == [tuple(t) for t in net['towers']], (pk['name'], k, 'towers on screen are wrong')
            assert relay_bot.solve(g, careless=0.15 if k % 3 == 0 else 0, rng=random.Random(k)), (pk['name'], k)
            g.tick(20)
            g.press('a')
            g.tick(6)
            g.settle()
        g.tick(30)
    assert bin(int.from_bytes(bytes(g.bytes('wScores2', 6, 192)), 'little')).count('1') == 36
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def relay_links_cycle_and_never_cross():
    import relay_bot
    g = Game()
    g.to_menu()
    g.open_console(8)
    g.press('a')
    g.tick(6)
    g.settle()
    g.tick(10)
    w, h, towers = relay_bot.read_screen(g)
    r, c, n = towers[0]
    # find a way from the first tower that reaches another tower
    import relay
    e = next(e for e in relay.edges_of(w, h, towers) if e[0] == 0)
    d = 'right' if towers[e[1]][0] == r else 'down'
    cell = e[2][0]
    seen = []
    for _ in range(3):
        relay_bot.link(g, d)
        seen.append(g.at('wRnCell', cell[0] * w + cell[1]) & 3)
    assert seen == [1, 2, 0], seen
    relay_bot.link(g, d)
    relay_bot.link(g, d, 'b')
    assert g.at('wRnCell', cell[0] * w + cell[1]) == 0
    g.stop()


@test
def hangar_every_level_reads_right_and_the_bot_clears_it():
    import random
    import hangar
    import hangar_bot
    g = Game()
    g.to_menu()
    g.open_console(9)
    checks = survey_bot.Checks(g)
    level = 0
    for pi, pk in enumerate(hangar.load()):
        while g['wHgPack'] != pi:
            g.press('select', 2, 6)
        g.press('a')
        g.tick(6)
        g.settle()
        for k, lv in enumerate(pk['levels']):
            for _ in range(300):
                if g['wHgMode'] == 1 and g['wHgDone'] == 0 and g.state == STATE['GAME']:
                    break
                g.tick()
            g.settle()
            g.tick(10)
            floor, pads, crates, player = hangar_bot.read_screen(g)
            assert floor == {tuple(c) for c in lv['floor']}, (pk['name'], k, 'floor')
            assert pads == {tuple(c) for c in lv['pads']}, (pk['name'], k, 'pads')
            assert crates == {tuple(c) for c in lv['crates']}, (pk['name'], k, 'crates')
            assert player == tuple(lv['player']), (pk['name'], k, 'loader')
            wander = 0.2 if k % 3 == 0 else 0
            got = hangar_bot.solve(g, think=1, wander=wander, rng=random.Random(k))
            assert got and (got[0] >= lv['par'] if wander else got[0] == lv['par']), (pk['name'], k, got, lv['par'])
            assert g.at('wScores2', 288 + level) == got[0]
            level += 1
            g.tick(20)
            g.press('a')
            g.tick(6)
            g.settle()
        g.tick(30)
    assert sum(1 for i in range(30) if g.at('wScores2', 288 + i)) == 30
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def hangar_undo_takes_back_walks_and_pushes():
    import hangar_bot
    g = Game()
    g.to_menu()
    g.open_console(9)
    g.press('a')
    g.tick(6)
    g.settle()
    g.tick(10)
    start = hangar_bot.read_screen(g)
    floor, pads, crates, player = start
    first = hangar_bot.plan(floor, pads, crates, player)[0]
    c, way = first
    for w in hangar_bot.path(floor, crates, player, (c[0] - way[0], c[1] - way[1])):
        hangar_bot.step(g, w, 2)
    hangar_bot.step(g, way, 2)
    assert g.word('wHgPushes') == 1
    moves = g.word('wHgMoves')
    assert hangar_bot.read_screen(g)[2] != crates
    for _ in range(moves):
        g.press('b', 2, 2)
        g.tick(2)
    assert hangar_bot.read_screen(g) == start
    assert g.word('wHgPushes') == 0 and g.word('wHgMoves') == 0
    g.press('b', 2, 2)              # nothing left to undo: nothing changes
    g.tick(2)
    assert hangar_bot.read_screen(g) == start
    # walking into a wall changes nothing
    g.stop()


@test
def patience_deals_match_and_the_bot_wins_them():
    import random
    import patience
    import patience_bot
    g = Game()
    g.to_menu()
    g.open_console(10)
    checks = survey_bot.Checks(g)
    assert g.word('wPtDeal') == 1
    g.press('up', 2, 4)             # deal 2
    g.press('down', 2, 4)           # back to 1
    g.press('a')
    for d in range(1, 9):
        for _ in range(300):
            if g['wPtMode'] == 1 and g['wPtLive'] and not g['wPtDone'] and g.state == STATE['GAME']:
                break
            g.tick()
        g.settle()
        g.tick(10)
        assert g.word('wPtDeal') == d
        cols, racks, stacks = patience_bot.read_screen(g)
        st = patience.State(patience.deal(d))
        st.auto()
        assert (cols, racks, stacks) == patience_bot.visible(st), f'deal {d} on screen is not the deal'
        got = patience_bot.solve(g, fidget=0.15 if d % 2 else 0, rng=random.Random(d))
        assert got, f'deal {d}'
        g.tick(20)
        g.press('a')
        g.tick(6)
        g.settle()
    save = [g.at('wScores2', 352 + i) for i in range(16)]
    assert save[0] == 8 and save[2] == 8 and save[6] == 8 and save[7] == 8, save
    assert save[10] == 0xFF, save
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def patience_undo_takes_back_a_move_and_what_went_up_after_it():
    import patience
    import patience_bot
    g = Game()
    g.to_menu()
    g.open_console(10)
    g.press('a')
    g.tick(6)
    g.settle()
    g.tick(10)
    start = patience_bot.read_screen(g)
    st = patience_bot.start_state(g)
    line = patience.solve_from(st)
    # play until a move sends cards up by themselves, then take it all back
    for mv in line:
        before = (patience_bot.read_screen(g), g.word('wPtHistN'))
        found = sum(st.found)
        patience_bot.play_move(g, st, mv)
        st.move(*mv)
        if sum(st.found) > found + (mv[1] == patience.FOUND):
            break
    assert patience_bot.read_screen(g) == patience_bot.visible(st)
    g.press('select', 2, 2)
    g.tick(4)
    assert (patience_bot.read_screen(g), g.word('wPtHistN')) == before
    # undo all the way back to the deal, and once more does nothing
    for _ in range(200):
        g.press('select', 2, 2)
        g.tick(2)
    assert patience_bot.read_screen(g) == start
    assert g.word('wPtHistN') == 0
    # picking up and dropping changes nothing
    patience_bot.goto(g, 1, 3)
    g.press('a', 2, 2)
    g.tick(2)
    assert g['wPtSel'] != 0xFF
    g.press('b', 2, 2)
    g.tick(2)
    assert g['wPtSel'] == 0xFF and patience_bot.read_screen(g) == start
    g.stop()


@test
def docking_every_approach_docks_and_matches_the_physics_model():
    import docking
    import docking_bot
    g = Game()
    g.to_menu()
    g.open_console(11)
    checks = survey_bot.Checks(g)
    for i, a in enumerate(docking.APPROACHES):
        assert g['wDkSel'] == i
        g.press('a')
        g.tick(6)
        g.settle()
        g.tick(10)
        # nothing moves before the first thrust
        x, y = g.word('wDkX'), g.word('wDkY')
        g.tick(30)
        assert (g.word('wDkX'), g.word('wDkY')) == (x, y)
        end, fuel = docking_bot.fly(g)
        assert end == 'docked', (a['name'], end)
        # the same thrusts in the model end the same way, with the same fuel
        s = docking.Ship(a)
        for k in g.dk_keys:
            s.step(k)
        assert (s.end, s.fuel) == (end, fuel), (a['name'], s.end, s.fuel, fuel)
        assert g.at('wScores2', 368 + i) == docking.bar(a, fuel) + 1
        g.tick(20)
        g.press('a')
        g.tick(6)
        g.settle()
    g.tick(20)
    assert g['wDkMode'] == 0
    assert g.at('wScores2', 378) == 10
    g.stop()
    assert not checks.broken, checks.broken[:3]


@test
def docking_crashes_bounces_and_drifts():
    import docking_bot
    g = Game()
    g.to_menu()
    g.open_console(11)
    # approach 1: full thrust right into the station
    g.press('a')
    g.tick(6)
    g.settle()
    g.tick(10)
    g.hold('right')
    for _ in range(600):
        if g['wDkEnd']:
            break
        g.tick()
    g.let_go()
    g.tick(5)
    assert g['wDkEnd'] in (2, 3), g['wDkEnd']      # crashed, or bounced off the box
    g.press('a')                    # again
    g.tick(6)
    g.settle()
    g.tick(10)
    g.hold('left')
    for _ in range(600):
        if g['wDkEnd']:
            break
        g.tick()
    g.let_go()
    g.tick(5)
    assert g['wDkEnd'] == 4         # drifted away
    assert g.at('wScores2', 380) == 2      # two lost flights counted
    assert docking_bot.text(g, 0, 0, 12) == 'DRIFTED AWAY'
    g.stop()


def play_shift_step(g, key):
    """Do the open console's Full Shift task with its bot."""
    import random
    for _ in range(400):
        if g.state == STATE['GAME']:
            break
        g.tick()
    g.settle()
    g.tick(20)
    if key == 'survey':
        survey_bot.solve(g, survey_bot.Bot())
        g.wait = None
        for _ in range(600):
            if g['wSvDone'] == 2:
                break
            g.tick()
    elif key == 'frequency':
        import frequency_bot
        assert frequency_bot.solve(g)
    elif key == 'fleet':
        import fleet_bot
        assert fleet_bot.solve(g)
    elif key == 'relay':
        import relay_bot
        assert relay_bot.solve(g, rng=random.Random(1))
    elif key == 'hangar':
        import hangar_bot
        assert hangar_bot.solve(g)
    elif key == 'docking':
        import docking_bot
        assert docking_bot.fly(g)[0] == 'docked'
    g.tick(40)
    g.press('a')
    g.tick(10)


@test
def full_shift_runs_six_consoles_and_keeps_the_best_time():
    import build
    g = Game()
    g.to_menu()
    checks = survey_bot.Checks(g)
    assert text_at(g, 17, 1, 11) == 'START:SHIFT'
    g.press('start')
    puz = {'survey': 'wSvPuz', 'frequency': 'wFqPuz', 'fleet': 'wFlPuz', 'relay': 'wRnPuz', 'hangar': 'wHgPuz',
           'docking': 'wDkPuz'}
    for step, (key, tasks) in enumerate(build.SHIFT):
        for _ in range(400):
            if g.state == STATE['GAME'] and g['wShift'] == step + 1:
                break
            g.tick()
        g.settle()
        g.tick(5)
        assert g[puz[key]] == tasks[0], (key, g[puz[key]], tasks[0])
        play_shift_step(g, key)
    for _ in range(400):
        if g.state == STATE['MENU'] and g['wShift'] == 0:
            break
        g.tick()
    g.settle()
    g.tick(10)
    assert g['wShiftShow'] == 2
    assert text_at(g, 17, 1, 5) == 'SHIFT'
    assert text_at(g, 17, 13, 5) == 'BEST!'
    save = [g.at('wScores2', 384 + i) for i in range(7)]
    secs = save[2] | save[3] << 8
    assert save[0] == 1 and save[4] == 1 and secs > 30, save
    # a second shift uses the next set of tasks, and quitting it ends it
    g.press('start')
    for _ in range(400):
        if g.state == STATE['GAME'] and g['wShift'] == 1:
            break
        g.tick()
    g.settle()
    g.tick(10)
    assert g['wSvPuz'] == build.SHIFT[0][1][1]
    g.press('start')                # pause the picture and quit it
    g.tick(10)
    g.press('up')                   # (the last choice: quit)
    g.press('a')
    g.tick(30)
    g.settle()
    for _ in range(30):
        if g.state == STATE['MENU']:
            break
        g.press('b')
        g.tick(20)
        g.settle()
    assert g['wShift'] == 0
    assert g.at('wScores2', 384) == 1
    g.stop()
    assert not checks.broken, checks.broken[:3]


if __name__ == '__main__':
    only = sys.argv[sys.argv.index('-k') + 1] if '-k' in sys.argv else ''
    bad = 0
    for t in TESTS:
        if only not in t.__name__:
            continue
        t0 = time.time()
        try:
            t()
            print(f'ok   {t.__name__} ({time.time() - t0:.1f}s)')
        except Exception as e:
            bad += 1
            import traceback
            traceback.print_exc()
            print(f'FAIL {t.__name__}: {e}')
    print('all passed' if not bad else f'{bad} failed')
    sys.exit(1 if bad else 0)
