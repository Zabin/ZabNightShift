# Night Shift

A Game Boy Color cartridge of puzzle and reflex consoles on the night shift
at a satellite ground station. Original game, original art and puzzles.
Game Boy Color only (an original Game Boy shows a message), MBC5 with a
battery save, 256 KB.

`NightShift.gbc` is the ROM. It runs in any GBC emulator (mGBA, SameBoy,
Gambatte, Emulicious) or on a flash cart.

![Title](docs/screens/title.png) ![Ops floor, page 1](docs/screens/menu.png) ![Ops floor, page 2](docs/screens/menu2.png)

**[Playtest report](docs/PLAYTEST.md):** every console played by bots and a
save-state explorer, with results per game and the rules checked on every
frame. It is refreshed with every update.

## The consoles

| Console | What it is | Controls |
|---|---|---|
| **Sky Survey** | Picture logic: number clues tell how many filled cells run in each row and column. 48 pictures in three packs: Training (5x5), Survey (10x10), Deep Field (12x12). Every puzzle is proven to have one answer that line logic alone can reach. | A fill, B mark X (hold either and move to paint a line), Start pause (resume, restart, clear X, quit; quitting keeps the grid), Select on the list changes pack |
| **Debris Sweep** | Clear a sector without hitting debris; numbers count debris next door. Three sizes, first reveal is always safe. | A reveal (on a number: clear its neighbours once enough flags are down), B flag, Start pause |
| **Uplink** | Turn cable tiles until every terminal links back to the dish. A new network is generated each time. Three sizes. | A turn, B turn back, Start pause |
| **Decrypt** | Break a 4-symbol code in 10 tries. Solid pegs: right symbol, right place. Hollow: right symbol, wrong place. Standard (no repeats) or Hard (repeats). | Left/right slot, up/down symbol, A send, B clear, Start pause |
| **Spectrum** | Flipping-disc strategy on an 8x8 board against the station computer: Cadet, Officer, Commander. | D-pad, A place, B show your legal moves, Start pause |
| **Frequency Plan** | Number logic: fill a 6x6 grid with channels 1 to 6, none twice in a row, column or 2x3 sector. 40 plans in three packs: Day Roster, Night Roster (needs pairs and pointing), Even Band (shaded cells hold even channels, very few givens). Every plan is proven to have one answer that logic alone reaches. | Select picks the pen channel (hold Select and Left/Right to go back), A sets it (again clears it), B notes it in an empty cell, Start pause; clashing channels turn red |
| **Fleet Plot** | Hidden-satellite logic: each row and column shows how many satellite cells it holds, and a few cells are revealed. Satellites are straight runs of 1 to 4 cells that never touch, not even at a corner. 36 skies: Low Orbit (8x8), High Orbit (10x10), Deep Space (10x10, two to five revealed cells). Every sky is proven to have one answer. | A marks a satellite cell (again clears it), B marks open sky, hold either and move to paint, Start pause; pieces join up as you mark them, corner touches turn red, the fleet panel counts finished ships |
| **Relay Net** | Connection logic: link relay towers so each has the number of links it shows. Links run straight across or down, one or two side by side, never cross, and every tower must end up in one network. 36 networks: Local 6x6, Regional 8x7, Continental 9x7. Every network is proven to have one answer. | D-pad moves; on a tower, hold A and press a direction to add a link that way (none, one, two, then none again), hold B and press a direction to cut it, Start pause; towers turn green when they have their links and red when over |
| **Tracking Pass** | Keep the antenna on a satellite through five passes of a shift. The tracks come from orbit geometry. | D-pad slews, hold A to slew faster (it heats up), A between passes |

Three more consoles are on the way (Hangar, Night Patience, Docking); the
menu shows them as OFFLINE until they are built.

On the ops menu: up/down picks a console, left/right turns between the two
floors of six, A opens it, Select cycles
sound and music / sound only / silent, B goes back to the title.
Progress saves by itself: pictures solved and best times, fields cleared,
networks linked, codes broken, your record against each computer level and
your best tracking shift.

## Screenshots

| | |
|---|---|
| ![Sky Survey list](docs/screens/survey-list.png) | ![Sky Survey solved](docs/screens/survey-solved.png) |
| Sky Survey: the Deep Field pack | Sky Survey: a solved picture |
| ![Debris Sweep](docs/screens/sweep.png) | ![Uplink](docs/screens/uplink.png) |
| Debris Sweep: a cleared sector | Uplink: a linked network |
| ![Decrypt](docs/screens/decrypt.png) | ![Spectrum](docs/screens/spectrum.png) |
| Decrypt: a code broken in 4 tries | Spectrum: against the Commander |
| ![Tracking Pass](docs/screens/tracking.png) | ![Frequency Plan list](docs/screens/frequency-list.png) |
| Tracking Pass: the antenna locked on | Frequency Plan: the Even Band pack |
| ![Frequency Plan](docs/screens/frequency.png) | ![Frequency Plan filed](docs/screens/frequency-filed.png) |
| Frequency Plan: a Night Roster plan, notes and clashes | Frequency Plan: an Even Band plan filed |
| ![Fleet Plot](docs/screens/fleet.png) | ![Fleet Plot plotted](docs/screens/fleet-plotted.png) |
| Fleet Plot: a Deep Space sky part done | Fleet Plot: a High Orbit fleet plotted |
| ![Relay Net](docs/screens/relay.png) | ![Relay Net linked](docs/screens/relay-linked.png) |
| Relay Net: a Continental network half done, one tower over | Relay Net: a Regional network up |

The pictures come from `python3 tools/screens.py`, which plays every console
with its bot, saves what it sees and rewrites the playtest report.

## Build and test

Needs Python 3 and `pip install pyboy pillow` (pyboy for the tests only).

    python3 tools/build.py                  # NightShift.gbc and NightShift.sym.json
    python3 tools/nonogram.py               # proves every picture has one answer
    python3 tools/channels.py               # proves every Frequency Plan has one answer
    python3 tools/fleet.py                  # proves every Fleet Plot sky has one answer
    python3 tools/relay.py                  # proves every Relay Net network has one answer
    python3 tests/test_game.py              # 16 tests in a headless Game Boy Color
    python3 tools/playbot.py --out DIR      # bots play every console, results.json
    python3 tools/explore.py --minutes 30   # save-state explorer with per-frame checks

The assembler (`tools/asm.py`) is a small RGBDS-subset assembler in Python,
so no toolchain is needed. See CLAUDE.md for how the code is laid out.
