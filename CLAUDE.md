# Night Shift: notes for working on the code

## Layout
- `src/main.asm`: the kernel. Boot (double speed), state machine
  (TITLE, MENU, GAME, FADEOUT, FADEIN, DMG), fades, VBlank work (palettes,
  shadow-map upload by GDMA, a small VRAM copy queue), text and number
  helpers, joypad with d-pad repeat (`wJoyRep`), random numbers, save.
- `src/title.asm`, `src/menu.asm`: bank 1.
- `src/games/<name>.asm`: one console per ROM bank. Each bank starts with
  `jp Enter`, `jp Update`, `jp Status` ($4000/$4003/$4006). A game sets
  `wGameExit` to go back to the menu, or `wGameSwap` to fade out, call Enter
  again (its RAM kept) and fade in. Game RAM is $D000-$DDFF, labels prefixed
  per game (Sv, Ds, Ul, Dc, Sp, Tp, Fq, Fl, Rn, Hg, Pt, Dk). The second
  floor's saved results are in `wScores2` (each game's `*_SAVE`/`*_SCORE`
  offset).
- Full Shift (`ShiftBegin`/`ShiftOn` in main.asm, `SHIFT` in build.py): six
  consoles back to back. A console in a shift calls `ShiftPuz` on its first
  entry (carry: open that task directly) and `ShiftDoneKeys` on its finished
  screen (NZ: the shift has the keys). Leaving a console any other way ends
  the shift.
- `src/ram.asm`: kernel RAM, the save block (`wSave` .. `wSaveEnd`, magic
  `NS2!`, two copies in SRAM with checksums; a version 1 save is carried over), the shadow map `wMapT`/`wMapA`.
- `tools/build.py` writes `src/gen/*.inc` (tiles, maps, palettes, texts, data
  banks) from `tools/art.py`, `tools/puzzles.py` and `tools/games/*.py`, then
  assembles. `src/gen/` is generated: never edit it.
- `tools/asm.py`: the assembler. No macros. A `jr` out of range is an error;
  `python3 tools/fixjr.py FILE` turns the offending ones into `jp`.

## Rules the code keeps
- All VRAM writes go through the shadow map (`wMapDirty`) or `QueueVram`;
  VBlank work must end before line 153 (the tests and explorer check it on
  every frame with a hook on `AfterVBlank`).
- Text uses the font in VRAM bank 1, tiles 0-63 = ASCII 32-95; text
  attribute = palette | $08.
- Sky Survey puzzles live in `tools/puzzles.py`; `tools/nonogram.py` must say
  `0 bad` (line-solvable, so the answer is unique) before a build ships.
  The same goes for `tools/channels.py`, `fleet.py`, `relay.py` and
  `hangar.py` (par proven); `tools/docking.py` must dock every approach.
  Docking's physics in docking.asm and docking.py must stay identical (a
  test replays the cartridge's thrusts in the model).

## Testing
- `tests/test_game.py`: 29 tests, run them all after any change.
- `tools/*_bot.py`: one player bot per console; `tools/playbot.py` runs them
  all from fresh boots; `tools/explore.py` is the Go-Explore save-state
  explorer (cells, per-frame Checks, replays that shrink). Add a rule to
  `Checks` in explore.py when you add a saved score or a new board.

## Every game update
- Update README.md (the consoles table, controls, screenshots) in the same
  change. Run `python3 tools/screens.py --explore 15` to refresh docs/screens/,
  the bot and explorer results in docs/playtest/ and docs/PLAYTEST.md; add a
  playbot session (with pictures) and explorer cells and rules for any new
  console. David asked for both on every update.
