#!/usr/bin/env python3
"""Writes docs/PLAYTEST.md, the playtest report, from the last bot run
(docs/playtest/bots/results.json) and explorer run
(docs/playtest/explorer/report.json). tools/screens.py runs it for you."""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLAY = os.path.join(ROOT, 'docs', 'playtest')
OUT = os.path.join(ROOT, 'docs', 'PLAYTEST.md')

NAMES = {'survey': 'Sky Survey', 'sweep': 'Debris Sweep', 'uplink': 'Uplink', 'decrypt': 'Decrypt',
         'spectrum': 'Spectrum', 'tracking': 'Tracking Pass', 'frequency': 'Frequency Plan',
         'fleet': 'Fleet Plot', 'relay': 'Relay Net', 'hangar': 'Hangar', 'patience': 'Night Patience', 'docking': 'Docking', 'shift': 'Full Shift (six consoles back to back)', 'masher': 'Button masher (whole cartridge)'}
LISTS = ['puzzles', 'fields', 'networks', 'codes', 'games', 'shifts', 'plans', 'skies']
PICTURES = {'survey': ['survey-solved.png'], 'sweep': ['sweep.png'], 'uplink': ['uplink.png'],
            'decrypt': ['decrypt.png'], 'spectrum': ['spectrum.png'], 'tracking': ['tracking.png'],
            'frequency': ['frequency.png', 'frequency-filed.png'], 'fleet': ['fleet.png', 'fleet-plotted.png'],
            'relay': ['relay.png', 'relay-linked.png'],
            'hangar': ['hangar-list.png', 'hangar.png', 'hangar-cleared.png'],
            'patience': ['patience-list.png', 'patience.png', 'patience-won.png'],
            'docking': ['docking-list.png', 'docking.png', 'docking-docked.png'],
            'shift': ['shift-hangar.png', 'shift-done.png']}

RULES = [
    ('cpu-left-rom', 'the CPU only runs code in ROM or HRAM'),
    ('vblank-overrun', 'the work done in VBlank finishes before line 153'),
    ('main-loop-hung', 'the main loop keeps running (its frame counter moves)'),
    ('bad-state / bad-game-bank', 'the state machine and the running console are always real ones'),
    ('save-magic-lost', 'a valid save stays valid'),
    ('solved-lost', 'nothing solved, found or filed is ever lost'),
    ('best-got-worse / counter-went-down', 'best times only improve; wins, clears and counts only go up'),
    ('cursor-outside', 'every cursor stays on its board'),
    ('solved-but-wrong', 'a puzzle is only called solved when it matches its answer'),
    ('given-changed / mark-off-board / bad-cell', "given numbers and revealed cells can't be changed; marks stay on the board"),
    ('timer-went-back / ok-count', 'timers only count up; line counts agree with the board'),
    ('loader-outside / loader-in-a-wall', "Hangar's loader stays on the floor, never inside a wall or a crate"),
    ('beat-par', "no Hangar level is cleared in fewer pushes than its proven par"),
    ('card-count / patience-illegal-change', "Night Patience always has all 52 cards, each once, and every change of the table is one legal move (with the cards sent up after it), an undo, or a fresh deal"),
    ('won-more-than-played', "no more deals won than played"),
    ('speed-over-limit / flew-through-a-wall / docking-physics-differ', "Docking's capsule never beats the speed limit or passes through anything, and every flight ends exactly as the physics model says"),
    ('blank-screen', 'the screen is never one flat colour for 3 seconds outside a fade'),
    ('*-bot-stuck', "a bot that reads the screen can always finish an honest board (so the clues on screen are right)"),
]


def summary(name, s):
    """One line on how the console did."""
    if not s.get('ok'):
        return 'session stopped: ' + s.get('error', '?')
    if name == 'survey':
        p = s['puzzles']
        return f"{sum(x['solved'] for x in p)} of {len(p)} pictures solved by 3 players"
    if name == 'sweep':
        f = s['fields']
        return f"{sum(x['result'] == 'won' for x in f)} of {len(f)} sectors cleared (random fields, some need a guess)"
    if name == 'uplink':
        n = s['networks']
        return f"{sum(x['linked'] for x in n)} of {len(n)} generated networks linked"
    if name == 'decrypt':
        c = s['codes']
        std = [x['tries'] for x in c if x['mode'] == 'standard' and x['result'] == 'won']
        hard = [x['tries'] for x in c if x['mode'] != 'standard' and x['result'] == 'won']
        return (f"{sum(x['result'] == 'won' for x in c)} of {len(c)} codes broken; average "
                f"{sum(std) / max(1, len(std)):.1f} tries on Standard, {sum(hard) / max(1, len(hard)):.1f} on Hard")
    if name == 'spectrum':
        out = []
        for lv in ('Cadet', 'Officer', 'Commander'):
            g = [x for x in s['games'] if x['computer'] == lv]
            out.append(f"{lv} lost {sum(x['result'] == 'win' for x in g)} of {len(g)}")
        return '; '.join(out)
    if name == 'tracking':
        return ', '.join(f"{x['reaction_ms']} ms reactions: {x['shift_pct']}%" for x in s['shifts'])
    if name == 'frequency':
        p = s['plans']
        return f"{sum(x['filed'] for x in p)} of {len(p)} plans filed by 3 players across the 3 packs"
    if name == 'fleet':
        p = s['skies']
        return f"{sum(x['plotted'] for x in p)} of {len(p)} skies plotted by 3 players across the 3 packs"
    if name == 'relay':
        p = s['networks']
        return f"{sum(x['linked'] for x in p)} of {len(p)} networks linked by 3 players across the 3 packs"
    if name == 'hangar':
        p = s['levels']
        par = sum(1 for x in p if x['pushes'] == x['par'])
        return (f"{sum(x['cleared'] for x in p)} of {len(p)} levels cleared by 3 players across the 3 packs, "
                f"{par} at par")
    if name == 'patience':
        p = s['deals']
        return (f"{sum(x['won'] for x in p)} of {len(p)} deals won by 3 players (6 numbered, 6 random); "
                f"the table matched the rules after every move in {sum(x['rules_matched'] for x in p)}")
    if name == 'docking':
        out = []
        for who in dict.fromkeys(x['pilot'] for x in s['flights']):
            f = [x for x in s['flights'] if x['pilot'] == who]
            out.append(f"{who}: {sum(x['end'] == 'docked' for x in f)}/{len(f)} docked, "
                       f"{sum(x['stars'] for x in f)} stars")
        return '; '.join(out)
    if name == 'shift':
        return '; '.join(f"shift {x['shift']}: {sum(t['done'] for t in x['steps'])}/6 tasks in {x['minutes']}"
                         + (' (a new best)' if x['best'] else '') for x in s['shifts'])
    if name == 'masher':
        return f"{s['minutes']} minutes of random buttons; reached {', '.join(s['consoles_reached'])}"
    return ''


def table(rows):
    keys = list(rows[0])
    out = ['| ' + ' | '.join(k.replace('_', ' ').capitalize() for k in keys) + ' |',
           '|' + '---|' * len(keys)]
    for r in rows:
        cells = []
        for k in keys:
            v = r[k]
            if isinstance(v, bool):
                v = 'yes' if v else '**no**'
            elif isinstance(v, list):
                v = ', '.join(str(x) for x in v)
            cells.append(str(v))
        out.append('| ' + ' | '.join(cells) + ' |')
    return out


def main():
    bots = json.load(open(os.path.join(PLAY, 'bots', 'results.json')))
    exp_path = os.path.join(PLAY, 'explorer', 'report.json')
    exp = json.load(open(exp_path)) if os.path.exists(exp_path) else None
    ses = bots['sessions']
    broken = sum(s.get('rules_broken_count', 0) for s in ses.values())
    played = sum(s.get('minutes_played', 0) for s in ses.values())
    lines = ['# Night Shift playtest report', '',
             f"Bots played the ROM on {bots.get('date', '?')} (build `{bots['rom_sha1'][:10]}`), "
             f"each console from a fresh power-on, {played / 60:.1f} hours of game time in all, "
             f"with every frame checked against the rules below. "
             + ('**No rule broke.**' if not broken else f'**{broken} broken rules: see below.**'), '',
             '## At a glance', '',
             '| Console | Result | Game time | Rules broken |', '|---|---|---|---|']
    for name, s in ses.items():
        lines.append(f"| {NAMES.get(name, name)} | {summary(name, s)} | {s.get('minutes_played', 0)} min | "
                     f"{s.get('rules_broken_count', 0)} |")
    if exp:
        cov = exp['coverage']
        lines += ['', '## Save-state explorer', '',
                  f"The explorer (Go-Explore with save states) played for {exp['minutes_wall']} minutes: "
                  f"{exp['minutes_played'] / 60:.1f} hours of game time in {exp['bursts']} bursts, reaching "
                  f"{exp['cells']} distinct game states. It broke "
                  + (f"{len(exp['broken'])} rules." if exp['broken'] else 'no rule.')
                  + (f" Build `{exp['rom_sha1'][:10]}`." if exp.get('rom_sha1') else ''), '',
                  '| Console | States | Screens | Sizes, levels or packs played | Seen |', '|---|---|---|---|---|']
        for con in cov.get('consoles_opened', []):
            c = cov.get(con, {})
            seen = []
            if c.get('end_states_seen'):
                seen.append('round ends ' + ', '.join(map(str, c['end_states_seen'])))
            if c.get('paused'):
                seen.append('pause')
            if con == 'tracking':
                seen.append('passes ' + ', '.join(str(p + 1) for p in c.get('passes_reached', [])))
                if c.get('overheated'):
                    seen.append('overheat')
            played_ = c.get('sizes_or_levels_played', c.get('phases_seen', []))
            lines.append(f"| {NAMES.get(con, con)} | {c.get('cells', 0)} | {', '.join(c.get('screens', []))} | "
                         f"{', '.join(map(str, played_))} | {'; '.join(seen)} |")
        not_yet = [NAMES[k] for k in NAMES if k not in cov.get('consoles_opened', []) and k not in ('masher', 'shift')
                   and k in ses]
        if not_yet:
            lines += ['', f"Not explored in this run (built after it): {', '.join(not_yet)}."]
        if 'shift' in ses:
            lines += ['', 'Full Shift runs the consoles above one after another; the bots play it '
                      '(see the table at the top), and the explorer can start it from the menu.']
        for b in exp['broken']:
            lines.append(f"- `{b['rule']}`: {b.get('detail', '')} (replay `{os.path.basename(b['path'])}`)")
    lines += ['', '## Rules checked on every frame', '']
    lines += [f'- `{r}`: {d}' for r, d in RULES]
    lines += ['', '## Each console', '']
    for name, s in ses.items():
        lines += [f'### {NAMES.get(name, name)}', '', summary(name, s) + '.', '']
        for k in LISTS:
            if s.get(k):
                lines += table(s[k]) + ['']
        pics = [p for p in PICTURES.get(name, []) if os.path.exists(os.path.join(ROOT, 'docs', 'screens', p))]
        if pics:
            lines += [' '.join(f'![{NAMES[name]}](screens/{p})' for p in pics), '']
        if s.get('rules_broken'):
            lines += ['Broken rules:', ''] + [f"- `{b['rule']}` at frame {b['frame']}: {b['detail']}"
                                              for b in s['rules_broken']] + ['']
    lines += ['## How to run it again', '',
              '    python3 tools/screens.py --explore 15   # bots, screenshots, 15 minutes of explorer, this report',
              '', 'The bots read the screen (clues, counts, revealed cells) rather than the answers, so a '
              'wrong clue on screen shows up as a bot that gets stuck.', '']
    open(OUT, 'w').write('\n'.join(lines))
    print('wrote', OUT)


if __name__ == '__main__':
    main()
