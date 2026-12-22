; ram.asm - every kernel variable. Game RAM lives at $D000 (see GAME_RAM).

DEF STATE_TITLE   EQU 0
DEF STATE_MENU    EQU 1
DEF STATE_GAME    EQU 2
DEF STATE_FADEOUT EQU 3
DEF STATE_FADEIN  EQU 4
DEF STATE_DMG     EQU 5

DEF NUM_PUZ_SAVE  EQU 64        ; room in the save for this many puzzles
DEF GAME_RAM      EQU $D000     ; each game's own variables ($D000-$DDFF)
DEF GAME_RAM_SIZE EQU $E00

SECTION "Shadow OAM", WRAM0[$C000]
ShadowOAM:: ds 160

SECTION "Variables", WRAM0[$C100]
wIsCGB:: ds 1
wFrame:: ds 1
wJoyHeld:: ds 1
wJoyPressed:: ds 1
wJoyRep:: ds 1                  ; pressed, plus the d-pad repeating while held
wRepT:: ds 1
wIdle:: ds 2
wState:: ds 1
wNextState:: ds 1
wCurBank:: ds 1
wRand:: ds 2
wTmp:: ds 8
wTextAttr:: ds 1
wCornerPal:: ds 1               ; sprite palette for Corners                ; attribute for PutText (palette | $08 for the font bank)

; games tell the kernel what to do next
wGameBank:: ds 1                ; the ROM bank of the game now running
wGameExit:: ds 1                ; 1: back to the ops menu
wGameSwap:: ds 1                ; 1: fade out, call Enter again (game RAM kept), fade in
wKeepRam:: ds 1
wMenuSel:: ds 1                 ; the menu line last chosen
wStatusBuf:: ds 20              ; a console's one-line status for the menu

; palettes: the screen's own (target), and what is shown after the fade
wPalTarget:: ds 128
wPalOut:: ds 128
wFade:: ds 1                    ; 0 = full colour .. 8 = black
wFadeT:: ds 1
wPalDirty:: ds 1
wPalUpload:: ds 1
wRowLo:: ds 1
wRowHi:: ds 1
wTmpR:: ds 1
wTmpG:: ds 1

wMapDirty:: ds 1                ; bit 0 tiles, bit 1 attributes: upload in VBlank
; VRAM copies from work RAM for VBlank (see QueueVram)
wVq:: ds 6 * 4
wVqN:: ds 1
wLcdc:: ds 1

; sound
wMusPtr:: ds 2
wMusStart:: ds 2
wMusTimer:: ds 1
wMusOn:: ds 1
wSfxPtrLo:: ds 1
wSfxPtrHi:: ds 1
wSfxTimer:: ds 1
wSfxBuf:: ds 12

; Full Shift: one task from each of six consoles, back to back, timed
wShift:: ds 1                   ; the step (1-6), 0 not in a shift
wShiftK:: ds 1                  ; which set of tasks this shift uses
wShiftPuz:: ds 1                ; the task for the console now open
wShiftNext:: ds 1               ; the console finished its task
wShiftFrames:: ds 1
wShiftSecs:: ds 2
wShiftShow:: ds 1               ; 1: the menu shows the shift just finished, 2: and it was a best

; the battery save: wSave..wSaveEnd
wSave::
wMagic:: ds 4
wSolved:: ds NUM_PUZ_SAVE       ; Sky Survey: 1 once solved
wBest:: ds NUM_PUZ_SAVE * 2     ; best time in seconds (0 = none)
wResId:: ds 1                   ; the unfinished puzzle ($FF = none)
wResTime:: ds 2
wResCells:: ds 144
wOptSound:: ds 1
wOptMusic:: ds 1
wScores:: ds 32                 ; the other consoles' best results
wSaveV1End::                    ; (a version 1 save ended here)
wScores2:: ds 400               ; the second floor's results (see each game's _SCORE)
wSaveEnd::
DEF SAVE_LEN EQU wSaveEnd - wSave
DEF SAVE_V1_LEN EQU wSaveV1End - wSave

; the screen's map, uploaded whole by GDMA when it changes (rows 0-17, 32 wide)
SECTION "Shadow map", WRAM0[$C800]
wMapT:: ds 32 * 18
wMapA:: ds 32 * 18

SECTION "HRAM", HRAM[$FF8A]
hVBlank:: ds 1
