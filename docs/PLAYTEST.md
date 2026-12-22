# Night Shift playtest report

Bots played the ROM on 2026-12-22 (build `8ba1828add`), each console from a fresh power-on, 1.1 hours of game time in all, with every frame checked against the rules below. **No rule broke.**

## At a glance

| Console | Result | Game time | Rules broken |
|---|---|---|---|
| Sky Survey | 9 of 9 pictures solved by 3 players | 9.7 min | 0 |
| Debris Sweep | 8 of 12 sectors cleared (random fields, some need a guess) | 7.0 min | 0 |
| Uplink | 9 of 9 generated networks linked | 1.8 min | 0 |
| Decrypt | 12 of 12 codes broken; average 3.5 tries on Standard, 5.3 on Hard | 1.3 min | 0 |
| Spectrum | Cadet lost 3 of 3; Officer lost 1 of 3; Commander lost 0 of 3 | 5.3 min | 0 |
| Tracking Pass | 100 ms reactions: 90%, 200 ms reactions: 69%, 333 ms reactions: 38%, 500 ms reactions: 25% | 5.0 min | 0 |
| Frequency Plan | 9 of 9 plans filed by 3 players across the 3 packs | 3.2 min | 0 |
| Fleet Plot | 9 of 9 skies plotted by 3 players across the 3 packs | 2.1 min | 0 |
| Relay Net | 9 of 9 networks linked by 3 players across the 3 packs | 1.5 min | 0 |
| Hangar | 9 of 9 levels cleared by 3 players across the 3 packs, 9 at par | 1.5 min | 0 |
| Night Patience | 12 of 12 deals won by 3 players (6 numbered, 6 random); the table matched the rules after every move in 12 | 15.2 min | 0 |
| Docking | quick (0 ms lag): 10/10 docked, 28 stars; average (133 ms lag): 9/10 docked, 10 stars; slow (267 ms lag): 4/10 docked, 6 stars | 3.4 min | 0 |
| Full Shift (six consoles back to back) | shift 1: 6/6 tasks in 0:57 (a new best); shift 2: 6/6 tasks in 1:02 | 2.2 min | 0 |
| Button masher (whole cartridge) | 6 minutes of random buttons; reached relay, spectrum, survey, sweep, uplink | 6.0 min | 0 |

## Save-state explorer

The explorer (Go-Explore with save states) played for 15.0 minutes: 6.5 hours of game time in 777 bursts, reaching 573 distinct game states. It broke no rule. Build `8ba1828add`.

| Console | States | Screens | Sizes, levels or packs played | Seen |
|---|---|---|---|---|
| Decrypt | 10 | code, setup | 0, 1 | round ends 1; pause |
| Docking | 200 | flight, list | 0, 1, 2, 3 | round ends 1, 2, 3, 4; pause |
| Fleet Plot | 43 | board, list | 0, 1, 2, 3, 4, 5, 6, 8 | round ends 1; pause |
| Frequency Plan | 45 | board, list | 0, 1, 2, 3, 4, 5, 7, 8, 9 | round ends 1; pause |
| Hangar | 25 | board, list | 0, 1, 2, 3, 4, 6 | round ends 1; pause |
| Night Patience | 65 | list, table | 0, 1, 2, 3, 4, 5, 6, 8 | round ends 1; pause |
| Relay Net | 18 | board, list | 0, 1, 2, 3, 5 | round ends 1; pause |
| Spectrum | 14 | board, setup | 0, 1, 2 | pause |
| Sky Survey | 34 | board, list | 0, 1, 2, 4, 5, 6, 7 | round ends 1, 2; pause |
| Debris Sweep | 38 | field, setup | 0, 1, 2 | round ends 1, 2; pause |
| Tracking Pass | 21 | shift | 0, 1, 2, 3, 4 | passes 1, 2, 3, 4, 5 |
| Uplink | 20 | net, setup | 0, 1, 2 | round ends 1; pause |

Full Shift runs the consoles above one after another; the bots play it (see the table at the top), and the explorer can start it from the menu.

## Rules checked on every frame

- `cpu-left-rom`: the CPU only runs code in ROM or HRAM
- `vblank-overrun`: the work done in VBlank finishes before line 153
- `main-loop-hung`: the main loop keeps running (its frame counter moves)
- `bad-state / bad-game-bank`: the state machine and the running console are always real ones
- `save-magic-lost`: a valid save stays valid
- `solved-lost`: nothing solved, found or filed is ever lost
- `best-got-worse / counter-went-down`: best times only improve; wins, clears and counts only go up
- `cursor-outside`: every cursor stays on its board
- `solved-but-wrong`: a puzzle is only called solved when it matches its answer
- `given-changed / mark-off-board / bad-cell`: given numbers and revealed cells can't be changed; marks stay on the board
- `timer-went-back / ok-count`: timers only count up; line counts agree with the board
- `loader-outside / loader-in-a-wall`: Hangar's loader stays on the floor, never inside a wall or a crate
- `beat-par`: no Hangar level is cleared in fewer pushes than its proven par
- `card-count / patience-illegal-change`: Night Patience always has all 52 cards, each once, and every change of the table is one legal move (with the cards sent up after it), an undo, or a fresh deal
- `won-more-than-played`: no more deals won than played
- `speed-over-limit / flew-through-a-wall / docking-physics-differ`: Docking's capsule never beats the speed limit or passes through anything, and every flight ends exactly as the physics model says
- `blank-screen`: the screen is never one flat colour for 3 seconds outside a fade
- `*-bot-stuck`: a bot that reads the screen can always finish an honest board (so the clues on screen are right)

## Each console

### Sky Survey

9 of 9 pictures solved by 3 players.

| Puzzle | Size | Player | Solved | Minutes | Presses | Wrong fills fixed | Best time saved s |
|---|---|---|---|---|---|---|---|
| STAR | 5x5 | quick and careful | yes | 0.1 | 71 | 0 | 7 |
| CRESCENT MOON | 5x5 | quick and careful | yes | 0.1 | 72 | 0 | 8 |
| ROCKET | 5x5 | quick and careful | yes | 0.1 | 65 | 0 | 7 |
| SATELLITE | 5x5 | quick and careful | yes | 0.1 | 54 | 0 | 6 |
| COMMS SATELLITE | 10x10 | slow and careless | yes | 2.0 | 299 | 2 | 120 |
| LAUNCH VEHICLE | 10x10 | slow and careless | yes | 2.4 | 363 | 3 | 144 |
| SPACE HELMET | 10x10 | slow and careless | yes | 2.9 | 419 | 7 | 174 |
| ASTRONAUT | 12x12 | fills only, no X marks | yes | 0.9 | 325 | 0 | 50 |
| SPACE STATION | 12x12 | fills only, no X marks | yes | 0.7 | 269 | 0 | 42 |

![Sky Survey](screens/survey-solved.png)

### Debris Sweep

8 of 12 sectors cleared (random fields, some need a guess).

| Size | Result | Guesses | Minutes |
|---|---|---|---|
| 10x8, 10 debris | lost | 2 | 0.1 |
| 10x8, 10 debris | won | 0 | 0.1 |
| 10x8, 10 debris | won | 0 | 0.1 |
| 10x8, 10 debris | won | 0 | 0.1 |
| 16x12, 30 debris | won | 1 | 0.6 |
| 16x12, 30 debris | won | 1 | 0.6 |
| 16x12, 30 debris | won | 0 | 0.7 |
| 16x12, 30 debris | won | 0 | 0.5 |
| 20x16, 60 debris | lost | 1 | 1.3 |
| 20x16, 60 debris | lost | 6 | 1.3 |
| 20x16, 60 debris | won | 2 | 1.0 |
| 20x16, 60 debris | lost | 3 | 0.0 |

![Debris Sweep](screens/sweep.png)

### Uplink

9 of 9 generated networks linked.

| Size | Linked | Moves | Minutes |
|---|---|---|---|
| 5x5 | yes | 21 | 0.1 |
| 5x5 | yes | 20 | 0.1 |
| 5x5 | yes | 30 | 0.1 |
| 7x7 | yes | 38 | 0.2 |
| 7x7 | yes | 43 | 0.2 |
| 7x7 | yes | 39 | 0.2 |
| 9x8 | yes | 65 | 0.3 |
| 9x8 | yes | 58 | 0.3 |
| 9x8 | yes | 64 | 0.3 |

![Uplink](screens/uplink.png)

### Decrypt

12 of 12 codes broken; average 3.5 tries on Standard, 5.3 on Hard.

| Mode | Result | Tries |
|---|---|---|
| standard | won | 4 |
| standard | won | 4 |
| standard | won | 4 |
| standard | won | 5 |
| standard | won | 3 |
| standard | won | 1 |
| hard (repeats) | won | 4 |
| hard (repeats) | won | 6 |
| hard (repeats) | won | 6 |
| hard (repeats) | won | 6 |
| hard (repeats) | won | 3 |
| hard (repeats) | won | 7 |

![Decrypt](screens/decrypt.png)

### Spectrum

Cadet lost 3 of 3; Officer lost 1 of 3; Commander lost 0 of 3.

| Computer | Player | Score (player-computer) | Result | Minutes |
|---|---|---|---|---|
| Cadet | random | 41-23 | win | 0.5 |
| Cadet | greedy | 37-27 | win | 0.5 |
| Cadet | corners | 56-8 | win | 0.5 |
| Officer | random | 23-41 | loss | 0.5 |
| Officer | greedy | 23-41 | loss | 0.5 |
| Officer | corners | 35-29 | win | 0.5 |
| Commander | random | 17-47 | loss | 0.7 |
| Commander | greedy | 28-36 | loss | 0.6 |
| Commander | corners | 21-43 | loss | 0.7 |

![Spectrum](screens/spectrum.png)

### Tracking Pass

100 ms reactions: 90%, 200 ms reactions: 69%, 333 ms reactions: 38%, 500 ms reactions: 25%.

| Reaction ms | Passes pct | Shift pct |
|---|---|---|
| 100 | 97, 97, 90, 85, 82 | 90 |
| 200 | 76, 78, 71, 62, 61 | 69 |
| 333 | 47, 43, 40, 31, 33 | 38 |
| 500 | 29, 30, 27, 21, 22 | 25 |

![Tracking Pass](screens/tracking.png)

### Frequency Plan

9 of 9 plans filed by 3 players across the 3 packs.

| Pack | Plan | Player | Filed | Minutes | Givens |
|---|---|---|---|---|---|
| DAY ROSTER | 1 | quick | yes | 0.2 | 9 |
| DAY ROSTER | 2 | slow and careless | yes | 0.5 | 12 |
| DAY ROSTER | 3 | steady | yes | 0.3 | 10 |
| NIGHT ROSTER | 1 | quick | yes | 0.2 | 10 |
| NIGHT ROSTER | 2 | slow and careless | yes | 0.5 | 11 |
| NIGHT ROSTER | 3 | steady | yes | 0.2 | 10 |
| EVEN BAND | 1 | quick | yes | 0.2 | 6 |
| EVEN BAND | 2 | slow and careless | yes | 0.5 | 7 |
| EVEN BAND | 3 | steady | yes | 0.3 | 8 |

![Frequency Plan](screens/frequency.png) ![Frequency Plan](screens/frequency-filed.png)

### Fleet Plot

9 of 9 skies plotted by 3 players across the 3 packs.

| Pack | Sky | Player | Plotted | Minutes |
|---|---|---|---|---|
| LOW ORBIT | 1 | quick, marks sky too | yes | 0.2 |
| LOW ORBIT | 2 | slow and careless | yes | 0.1 |
| LOW ORBIT | 3 | steady | yes | 0.1 |
| HIGH ORBIT | 1 | quick, marks sky too | yes | 0.3 |
| HIGH ORBIT | 2 | slow and careless | yes | 0.2 |
| HIGH ORBIT | 3 | steady | yes | 0.2 |
| DEEP SPACE | 1 | quick, marks sky too | yes | 0.3 |
| DEEP SPACE | 2 | slow and careless | yes | 0.3 |
| DEEP SPACE | 3 | steady | yes | 0.2 |

![Fleet Plot](screens/fleet.png) ![Fleet Plot](screens/fleet-plotted.png)

### Relay Net

9 of 9 networks linked by 3 players across the 3 packs.

| Pack | Network | Player | Linked | Minutes | Towers |
|---|---|---|---|---|---|
| LOCAL | 1 | quick | yes | 0.0 | 8 |
| LOCAL | 2 | slow and careless | yes | 0.1 | 8 |
| LOCAL | 3 | steady | yes | 0.1 | 8 |
| REGIONAL | 1 | quick | yes | 0.1 | 13 |
| REGIONAL | 2 | slow and careless | yes | 0.2 | 13 |
| REGIONAL | 3 | steady | yes | 0.1 | 13 |
| CONTINENTAL | 1 | quick | yes | 0.3 | 17 |
| CONTINENTAL | 2 | slow and careless | yes | 0.2 | 17 |
| CONTINENTAL | 3 | steady | yes | 0.2 | 17 |

![Relay Net](screens/relay.png) ![Relay Net](screens/relay-linked.png)

### Hangar

9 of 9 levels cleared by 3 players across the 3 packs, 9 at par.

![Hangar](screens/hangar-list.png) ![Hangar](screens/hangar.png) ![Hangar](screens/hangar-cleared.png)

### Night Patience

12 of 12 deals won by 3 players (6 numbered, 6 random); the table matched the rules after every move in 12.

![Night Patience](screens/patience-list.png) ![Night Patience](screens/patience.png) ![Night Patience](screens/patience-won.png)

### Docking

quick (0 ms lag): 10/10 docked, 28 stars; average (133 ms lag): 9/10 docked, 10 stars; slow (267 ms lag): 4/10 docked, 6 stars.

![Docking](screens/docking-list.png) ![Docking](screens/docking.png) ![Docking](screens/docking-docked.png)

### Full Shift (six consoles back to back)

shift 1: 6/6 tasks in 0:57 (a new best); shift 2: 6/6 tasks in 1:02.

| Shift | Steps | Minutes | Best |
|---|---|---|---|
| 1 | {'console': 'survey', 'task': 12, 'done': True, 'seconds': 29.3}, {'console': 'frequency', 'task': 0, 'done': True, 'seconds': 10.7}, {'console': 'fleet', 'task': 0, 'done': True, 'seconds': 2.9}, {'console': 'relay', 'task': 0, 'done': True, 'seconds': 2.4}, {'console': 'hangar', 'task': 0, 'done': True, 'seconds': 3.4}, {'console': 'docking', 'task': 0, 'done': True, 'seconds': 3.0} | 0:57 | yes |
| 2 | {'console': 'survey', 'task': 15, 'done': True, 'seconds': 35.4}, {'console': 'frequency', 'task': 5, 'done': True, 'seconds': 9.8}, {'console': 'fleet', 'task': 5, 'done': True, 'seconds': 2.8}, {'console': 'relay', 'task': 7, 'done': True, 'seconds': 3.1}, {'console': 'hangar', 'task': 3, 'done': True, 'seconds': 3.3}, {'console': 'docking', 'task': 1, 'done': True, 'seconds': 2.7} | 1:02 | **no** |

![Full Shift (six consoles back to back)](screens/shift-hangar.png) ![Full Shift (six consoles back to back)](screens/shift-done.png)

### Button masher (whole cartridge)

6 minutes of random buttons; reached relay, spectrum, survey, sweep, uplink.

## How to run it again

    python3 tools/screens.py --explore 15   # bots, screenshots, 15 minutes of explorer, this report

The bots read the screen (clues, counts, revealed cells) rather than the answers, so a wrong clue on screen shows up as a bot that gets stuck.
