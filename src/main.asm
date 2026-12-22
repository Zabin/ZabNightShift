; main.asm - Night Shift: start-up, the main loop and the kernel.
;
; Build with:  python3 tools/build.py
;
; ROM map (MBC5): bank 0 = this kernel; bank 1 = the title and the ops menu;
; bank 2+ = one console (game) each, then their data banks.
; The CPU runs in double speed (Game Boy Color only).
;
; The screen: games and screens draw into a copy of the map in work RAM
; (wMapT tiles, wMapA attributes, rows 0-17) and set wMapDirty; VBlank copies
; it to video memory by general DMA. The 5x7 font sits in VRAM bank 1,
; tiles 0-63 = ASCII 32-95, so text works on every screen.

INCLUDE "hardware.inc"
INCLUDE "ram.asm"
INCLUDE "gen/defs.inc"

; every game bank starts with this header
DEF GAME_ENTER  EQU $4000       ; jp: draw the screen into the shadow map (LCD off)
DEF GAME_UPDATE EQU $4003       ; jp: one frame
DEF GAME_STATUS EQU $4006       ; jp: its one-line status for the menu into wStatusBuf

SECTION "VBlank interrupt", ROM0[$0040]
    push af
    ld a, 1
    ldh [hVBlank], a
    pop af
    reti

SECTION "Entry", ROM0[$0100]
    nop
    jp Start
    ; $0104-$014F: the cartridge header, written by tools/build.py

SECTION "Kernel", ROM0[$0150]
Start:
    di
    ld sp, $E000
    ld e, a                     ; A is $11 on a Game Boy Color
    call LcdOff
    ld hl, $C000
    ld bc, $1000
    xor a
    call MemFill                ; keeps DE
    ld hl, $D000
    ld bc, $1000 - $200         ; (not the stack)
    xor a
    call MemFill
    ld a, e
    cp $11
    ld a, 0
    jr nz, .notcgb
    inc a
.notcgb:
    ld [wIsCGB], a
    ld hl, $FF80                ; the sprite DMA routine runs from high RAM
    ld de, DmaRoutine
    ld bc, DmaRoutineEnd - DmaRoutine
    call MemCopy
    call ClearVram
    ld a, 1
    call SetBank
    ld a, [wIsCGB]
    and a
    jp z, NeedColour

    ; double speed
    ldh a, [rKEY1]
    bit 7, a
    jr nz, .fast
    ld a, 1
    ldh [rKEY1], a
    xor a
    ldh [rIE], a
    ld a, $30
    ldh [rP1], a
    stop
.fast:
    ld a, $A5
    ld [wRand], a
    ldh a, [rDIV]
    or 1
    ld [wRand + 1], a
    ld a, 1                     ; the font goes in VRAM bank 1, tiles 0-63
    ldh [rVBK], a
    ld hl, $8000
    ld de, FontTiles
    ld bc, FontTilesEnd - FontTiles
    call MemCopy
    xor a
    ldh [rVBK], a
    call SoundInit
    call LoadGame
    ld a, $FF
    ld [wJoyHeld], a
    xor a
    ldh [rIF], a
    ld a, 1                     ; VBlank interrupt only
    ldh [rIE], a
    ei
    ld a, STATE_TITLE
    call GoNow

MainLoop:
    call WaitVBlank
    ldh a, [rLY]                ; woken late (a long frame): skip the screen
    cp 144                      ; work this time
    jr c, AfterVBlank
    call $FF80                  ; sprites to the screen
    call VBlankWork
AfterVBlank::                   ; (the tests check the VBlank work ends in time here)
    call ReadJoypad
    call MusicTick
    call SfxTick
    ld hl, wFrame
    inc [hl]
    call RunState
    call PalRefresh
    jr MainLoop

RunState:
    ld a, [wState]
    add a, a
    ld e, a
    ld d, 0
    ld hl, StateTable
    add hl, de
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    jp hl

StateTable:
    dw StTitle, StMenu, StGame, StFadeOut, StFadeIn, StDmg

StTitle:
    ld a, 1
    call SetBank
    jp TitleUpdate
StMenu:
    ld a, 1
    call SetBank
    jp MenuUpdate
StGame:
    ld a, [wShift]
    and a
    jr z, .run
    ld hl, wShiftFrames         ; the shift clock
    inc [hl]
    ld a, [hl]
    cp 60
    jr c, .run
    xor a
    ld [hl], a
    ld hl, wShiftSecs
    call SecsTick
.run:
    ld a, [wGameBank]
    call SetBank
    call GAME_UPDATE
    ld a, [wGameExit]
    and a
    jr z, .swap
    xor a
    ld [wGameExit], a
    ld [wKeepRam], a
    call SaveGame
    ld a, [wShift]
    and a
    jr z, .menu
    ld a, [wShiftNext]
    and a
    jr z, .abort
    jp ShiftOn
.abort:
    xor a
    ld [wShift], a
.menu:
    ld a, STATE_MENU
    jp GoTo
.swap:
    ld a, [wGameSwap]
    and a
    ret z
    xor a
    ld [wGameSwap], a
    ld a, 1
    ld [wKeepRam], a
    ld a, STATE_GAME
    jp GoTo
StDmg:
    ret

; ---------------------------------------------------------------- screens and fades
; Fade to black, open state A's screen with the LCD off, fade back in.
GoTo:
    ld [wNextState], a
    ld a, STATE_FADEOUT
    ld [wState], a
    xor a
    ld [wFadeT], a
    ret

StFadeOut:
    ld hl, wFadeT
    inc [hl]
    ld a, [hl]
    and 1
    ret nz
    ld hl, wFade
    ld a, [hl]
    cp 8
    jr nc, .open
    inc [hl]
    ld a, 1
    ld [wPalDirty], a
    ret
.open:
    ld a, [wNextState]
    ; fall through
; Open the screen for state A now (LCD off while it loads), then fade in.
GoNow:
    ld [wNextState], a
    call LcdOff
    call ClearOam
    call $FF80
    call ClearShadow
    xor a
    ld [wVqN], a
    ld [wMapDirty], a
    ld [wGameExit], a
    ld [wGameSwap], a
    ld [wCornerPal], a
    ldh [rSCX], a
    ldh [rSCY], a
    ld a, LCDC_ON
    ld [wLcdc], a
    ld a, 8
    ld [wFade], a
    ld hl, wPalTarget           ; all palettes black until the screen sets them
    ld bc, 128
    xor a
    call MemFill
    ld a, [wNextState]
    add a, a
    ld e, a
    ld d, 0
    ld hl, EnterTable
    add hl, de
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    call .jump
    call ShadowNow
    call VqFlush
    ld a, 1
    ld [wPalDirty], a
    call PalRefresh
    call PalUploadNow
    ld a, [wLcdc]
    ldh [rLCDC], a
    ld a, STATE_FADEIN
    ld [wState], a
    xor a
    ld [wFadeT], a
    jp PadReleases
.jump:
    jp hl

EnterTable:
    dw EnTitle, EnMenu, EnGame, EnMenu, EnMenu, EnMenu

EnTitle:
    ld a, 1
    call SetBank
    jp TitleEnter
EnMenu:
    ld a, 1
    call SetBank
    jp MenuEnter
EnGame:
    ld a, [wKeepRam]
    and a
    jr nz, .keep
    ld hl, GAME_RAM
    ld bc, GAME_RAM_SIZE
    xor a
    call MemFill
.keep:
    xor a
    ld [wKeepRam], a
    ld a, [wGameBank]
    call SetBank
    jp GAME_ENTER

StFadeIn:
    ld hl, wFadeT
    inc [hl]
    ld a, [hl]
    and 1
    ret nz
    ld hl, wFade
    ld a, [hl]
    and a
    jr z, .done
    dec [hl]
    ld a, 1
    ld [wPalDirty], a
    ret
.done:
    ld a, [wNextState]
    ld [wState], a
    ret

; The status line of the console in bank A into wStatusBuf (from bank 1).
GameStatus:
    call SetBank
    call GAME_STATUS
    ld a, 1
    jp SetBank

; Start the console in bank A.
StartGame:
    ld [wGameBank], a
    xor a
    ld [wKeepRam], a
    ld a, STATE_GAME
    jp GoTo

; ---------------------------------------------------------------- Full Shift
DEF SHIFT_SAVE EQU wScores2 + 384   ; shifts done (2), best time (2), next task set, last time (2)

; Start a shift (from the menu's Start).
ShiftBegin:
    ld a, [SHIFT_SAVE + 4]
    ld [wShiftK], a
    inc a
    ld [SHIFT_SAVE + 4], a      ; the next shift gets the next set of tasks
    xor a
    ld [wShiftFrames], a
    ld [wShiftSecs], a
    ld [wShiftSecs + 1], a
    ld [wShiftNext], a
    ld [wShiftShow], a
    inc a
    ld [wShift], a
    call SaveGame
    jr ShiftOpen

; The console finished its task: the next one, or the end of the shift.
ShiftOn:
    xor a
    ld [wShiftNext], a
    ld a, [wShift]
    inc a
    ld [wShift], a
    cp SHIFT_STEPS + 1
    jr nc, ShiftFinish
; Open step wShift's console with its task in wShiftPuz.
ShiftOpen:
    ld a, [wShift]
    dec a
    ld l, a
    ld h, 0
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, de                  ; * 9
    ld de, ShiftTable
    add hl, de
    ld b, [hl]                  ; the console's bank
    inc hl
    ld a, [wShiftK]
    and 7
    ld e, a
    ld d, 0
    add hl, de
    ld a, [hl]
    ld [wShiftPuz], a
    ld a, b
    jp StartGame

ShiftFinish:
    xor a
    ld [wShift], a
    ld hl, SHIFT_SAVE
    inc [hl]
    jr nz, .c
    inc hl
    inc [hl]
.c:
    ld a, [wShiftSecs]
    ld [SHIFT_SAVE + 5], a
    ld a, [wShiftSecs + 1]
    ld [SHIFT_SAVE + 6], a
    ld a, 1
    ld [wShiftShow], a
    ld hl, SHIFT_SAVE + 2
    ld de, wShiftSecs
    call BetterTime
    jr nc, .save
    ld a, [wShiftSecs]
    ld [SHIFT_SAVE + 2], a
    ld a, [wShiftSecs + 1]
    ld [SHIFT_SAVE + 3], a
    ld a, 2
    ld [wShiftShow], a
.save:
    call SaveGame
    ld hl, SfxSolved
    call SfxPlay
    ld a, STATE_MENU
    jp GoTo

; For a console's first entry: carry set, and A = the task, in a shift.
ShiftPuz:
    ld a, [wShift]
    and a
    ret z                       ; (and clears carry)
    ld a, [wShiftPuz]
    scf
    ret

; For a console's finished screen: Z when not in a shift; in a shift NZ,
; and A, B or Start moves the shift on.
ShiftDoneKeys:
    ld a, [wShift]
    and a
    ret z
    ld a, [wJoyPressed]
    and PAD_A | PAD_B | PAD_START
    jr z, .wait
    ld a, 1
    ld [wShiftNext], a
    ld [wGameExit], a
    ld hl, SfxOpen
    call SfxPlay
.wait:
    or 1
    ret

; ---------------------------------------------------------------- the original Game Boy
NeedColour:
    ld hl, $8000
    ld de, FontTiles
    ld bc, FontTilesEnd - FontTiles
    call MemCopy
    ld hl, MAP0
    ld bc, $400
    xor a
    call MemFill
    ld hl, MAP0 + 32 * 7 + 4
    ld de, TxtNeed1
    call PutTextVram
    ld hl, MAP0 + 32 * 9 + 3
    ld de, TxtNeed2
    call PutTextVram
    ld a, %00011011             ; light text on dark
    ldh [rBGP], a
    ld a, %10010001
    ldh [rLCDC], a
    ld a, STATE_DMG
    ld [wState], a
.forever:
    halt
    nop
    jr .forever

; Text DE (ASCII, 0 ends) straight to VRAM at HL (LCD off).
PutTextVram:
    ld a, [de]
    and a
    ret z
    sub 32
    ld [hl+], a
    inc de
    jr PutTextVram

; ---------------------------------------------------------------- text into the shadow map
; HL = shadow map position for column B, row C.
MapPos:
    ld l, c
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                  ; row * 32
    ld a, l
    add a, b
    ld l, a
    ld a, h
    adc a, HIGH(wMapT)
    ld h, a
    ret

; Text DE (ASCII, 0 ends) at column B, row C, with attribute wTextAttr.
; DE moves past the 0; B moves past the text.
PutText:
    push bc
    call MapPos
    pop bc
.loop:
    ld a, [de]
    inc de
    and a
    jr z, .done
    sub 32
    ld [hl], a
    push hl
    ld a, l
    add a, LOW(wMapA - wMapT)
    ld l, a
    ld a, h
    adc a, HIGH(wMapA - wMapT)
    ld h, a
    ld a, [wTextAttr]
    ld [hl], a
    pop hl
    inc hl
    inc b
    jr .loop
.done:
    ld a, [wMapDirty]
    or 3
    ld [wMapDirty], a
    ret

; Put tile A with attribute E at column B, row C.
PutTile:
    push af
    call MapPos
    pop af
    ld [hl], a
    ld a, l
    add a, LOW(wMapA - wMapT)
    ld l, a
    ld a, h
    adc a, HIGH(wMapA - wMapT)
    ld h, a
    ld [hl], e
    ld a, [wMapDirty]
    or 3
    ld [wMapDirty], a
    ret

; Set attribute E at column B, row C (tile unchanged).
PutAttr:
    call MapPos
    ld a, l
    add a, LOW(wMapA - wMapT)
    ld l, a
    ld a, h
    adc a, HIGH(wMapA - wMapT)
    ld h, a
    ld [hl], e
    ld a, [wMapDirty]
    or 2
    ld [wMapDirty], a
    ret

; Fill a box: column B, row C, width D, height E, with tile A and attribute wTextAttr.
FillBox:
    ld [wTmp], a
.row:
    push bc
    push de
.col:
    push bc
    push de
    ld a, [wTextAttr]
    ld e, a
    ld a, [wTmp]
    call PutTile
    pop de
    pop bc
    inc b
    dec d
    jr nz, .col
    pop de
    pop bc
    inc c
    dec e
    jr nz, .row
    ret

; Text for the number A (0-255) at column B, row C: no leading zeros, width 3
; (right-aligned, spaces in front).
PutNum3:
    ld hl, wTmp + 4
    call NumText3
    ld de, wTmp + 4
    jp PutText

; wTmp+4..: A as 3 characters (spaces in front), then 0.
NumText3:
    push bc
    ld b, 0
    ld c, a
    ld a, " "
    ld [hl+], a
    ld [hl+], a
    ld [hl+], a
    ld [hl], 0
    dec hl
    ld a, c
.loop:
    call Div10                  ; A = A / 10, B = remainder
    ld c, a
    ld a, b
    add a, "0"
    ld [hl-], a
    ld a, c
    and a
    jr nz, .loop
    pop bc
    ret

; A / 10 -> A, remainder -> B.
Div10:
    ld b, 0
.l:
    cp 10
    jr c, .d
    sub 10
    inc b
    jr .l
.d:
    ld c, a
    ld a, b
    ld b, c
    ret

; Text "MM:SS" for HL seconds (capped 99:59) at column B, row C.
PutTime:
    push bc
    ld b, 0                     ; minutes
.min:
    ld a, h
    and a
    jr nz, .sub
    ld a, l
    cp 60
    jr c, .mdone
.sub:
    ld a, l
    sub 60
    ld l, a
    ld a, h
    sbc a, 0
    ld h, a
    inc b
    jr .min
.mdone:
    ld a, b
    cp 100
    jr c, .ok
    ld b, 99
    ld l, 59
.ok:
    ld de, wTmp
    ld a, b
    call Two
    ld a, ":"
    ld [de], a
    inc de
    ld a, l
    call Two
    xor a
    ld [de], a
    pop bc
    ld de, wTmp
    jp PutText
Two:                            ; A (0-99) as two digits at DE
    push bc
    call Div10
    add a, "0"
    ld [de], a
    inc de
    ld a, b
    add a, "0"
    ld [de], a
    inc de
    pop bc
    ret

; ---------------------------------------------------------------- VBlank work
VBlankWork:
    ld a, [wPalUpload]
    and a
    jr z, .map
    ; palettes this frame, and at most one map plane
    call PalUploadVBlank
    ld a, [wMapDirty]
    bit 0, a
    jr z, .attr1
    res 0, a
    ld [wMapDirty], a
    jp MapTilesUp
.attr1:
    bit 1, a
    ret z
    res 1, a
    ld [wMapDirty], a
    jp MapAttrsUp
.map:
    ld a, [wMapDirty]
    and a
    jr z, .vq
    push af
    xor a
    ld [wMapDirty], a
    pop af
    push af
    bit 0, a
    call nz, MapTilesUp
    pop af
    bit 1, a
    call nz, MapAttrsUp
.vq:
    jp VqRun

MapTilesUp:
    xor a
    ldh [rVBK], a
    ld a, HIGH(wMapT)
    ldh [rHDMA1], a
    ld a, LOW(wMapT)
    ldh [rHDMA2], a
    ld a, HIGH(MAP0)
    ldh [rHDMA3], a
    xor a
    ldh [rHDMA4], a
    ld a, 32 * 18 / 16 - 1
    ldh [rHDMA5], a
    ret

MapAttrsUp:
    ld a, 1
    ldh [rVBK], a
    ld a, HIGH(wMapA)
    ldh [rHDMA1], a
    ld a, LOW(wMapA)
    ldh [rHDMA2], a
    ld a, HIGH(MAP0)
    ldh [rHDMA3], a
    xor a
    ldh [rHDMA4], a
    ld a, 32 * 18 / 16 - 1
    ldh [rHDMA5], a
    xor a
    ldh [rVBK], a
    ret

; Queue a copy from work RAM to VRAM for VBlank: HL = source (16-aligned),
; DE = VRAM address, B = blocks of 16 (1-128), C = VRAM bank. Up to 4 a frame;
; a full queue drops the copy (carry set) so the caller can try again.
QueueVram:
    ld a, [wVqN]
    cp 4
    ccf
    ret c
    push hl
    push de
    ld e, a
    add a, a
    add a, e
    add a, a
    ld e, a
    ld d, 0
    ld hl, wVq
    add hl, de                  ; HL = the entry
    pop de
    ld a, e
    ld [wTmp + 6], a
    ld a, d
    ld [wTmp + 7], a
    pop de                      ; DE = source
    ld a, d
    ld [hl+], a
    ld a, e
    ld [hl+], a
    ld a, [wTmp + 7]
    ld [hl+], a
    ld a, [wTmp + 6]
    ld [hl+], a
    ld a, b
    dec a
    ld [hl+], a
    ld [hl], c
    ld hl, wVqN
    inc [hl]
    and a
    ret

VqRun:
    ld a, [wVqN]
    and a
    ret z
    ld b, a
    ld hl, wVq
.loop:
    ld a, [hl+]
    ldh [rHDMA1], a
    ld a, [hl+]
    ldh [rHDMA2], a
    ld a, [hl+]
    ldh [rHDMA3], a
    ld a, [hl+]
    ldh [rHDMA4], a
    ld a, [hl+]
    ld c, a
    ld a, [hl+]
    ldh [rVBK], a
    ld a, c
    ldh [rHDMA5], a
    dec b
    jr nz, .loop
    xor a
    ldh [rVBK], a
    ld [wVqN], a
    ret

; Run queued copies now (LCD off).
VqFlush:
    jp VqRun

; The whole shadow map to VRAM now (LCD off).
ShadowNow:
    call MapTilesUp
    call MapAttrsUp
    xor a
    ld [wMapDirty], a
    ret

ClearShadow:
    ld hl, wMapT
    ld bc, 32 * 18 * 2
    xor a
    jp MemFill

; ---------------------------------------------------------------- palettes and fading
PalUploadVBlank:
    bit 0, a
    jr z, .obj
    and $FE
    ld [wPalUpload], a
    ld a, $80
    ldh [rBCPS], a
    ld hl, wPalOut
    ld c, LOW(rBCPD)
    jr .copy
.obj:
    xor a
    ld [wPalUpload], a
    ld a, $80
    ldh [rOCPS], a
    ld hl, wPalOut + 64
    ld c, LOW(rOCPD)
.copy:
    ld b, 64
.loop:
    ld a, [hl+]
    ld [c], a
    dec b
    jr nz, .loop
    ret

; Copy all 128 palette bytes now (only with the LCD off).
PalUploadNow:
    ld a, $80
    ldh [rBCPS], a
    ld hl, wPalOut
    ld c, LOW(rBCPD)
    ld b, 64
.bg:
    ld a, [hl+]
    ld [c], a
    dec b
    jr nz, .bg
    ld a, $80
    ldh [rOCPS], a
    ld c, LOW(rOCPD)
    ld b, 64
.obj:
    ld a, [hl+]
    ld [c], a
    dec b
    jr nz, .obj
    xor a
    ld [wPalUpload], a
    ret

; wPalOut = wPalTarget faded toward black by wFade (0-8).
PalRefresh:
    ld a, [wPalDirty]
    and a
    ret z
    xor a
    ld [wPalDirty], a
    ld a, [wFade]
    ld b, a
    and 7
    swap a
    add a, a
    ld [wRowLo], a
    ld a, b
    srl a
    srl a
    srl a
    add a, HIGH(FadeTab)
    ld [wRowHi], a
    ld hl, wPalTarget
    ld de, wPalOut
    ld c, 64
.loop:
    push bc
    ld a, [hl+]
    ld b, a                     ; gggrrrrr
    ld a, [hl+]
    ld c, a                     ; 0bbbbbgg
    push hl
    ld a, b
    and 31
    call Fade1
    ld [wTmpR], a
    ld a, c
    and 3
    add a, a
    add a, a
    add a, a
    ld l, a
    ld a, b
    swap a
    srl a
    and 7
    or l
    call Fade1
    ld [wTmpG], a
    ld a, c
    srl a
    srl a
    and 31
    call Fade1
    add a, a
    add a, a
    ld c, a
    ld a, [wTmpG]
    srl a
    srl a
    srl a
    or c
    ld c, a                     ; high byte
    ld a, [wTmpG]
    swap a
    add a, a
    and $E0
    ld b, a
    ld a, [wTmpR]
    or b
    ld [de], a
    inc de
    ld a, c
    ld [de], a
    inc de
    pop hl
    pop bc
    dec c
    jr nz, .loop
    ld a, 3
    ld [wPalUpload], a
    ret

Fade1:
    push hl
    ld hl, wRowLo
    add a, [hl]
    ld l, a
    ld a, [wRowHi]
    ld h, a
    ld a, [hl]
    pop hl
    ret

; Copy palette data DE (B palettes) into wPalTarget at palette A (0-7 background, 8-15 sprites).
SetPals:
    add a, a
    add a, a
    add a, a
    ld l, a
    ld h, 0
    push de
    ld de, wPalTarget
    add hl, de
    pop de
    ld a, b
    add a, a
    add a, a
    add a, a
    ld c, a
    ld b, 0
    call MemCopy
    ld a, 1
    ld [wPalDirty], a
    ret

; Palette data in bank A at DE (B palettes) into wPalTarget at palette C.
SetPalsFromBank:
    ld [MBC_ROMB0], a
    ld a, c
    call SetPals
    ld a, [wCurBank]
    ld [MBC_ROMB0], a
    ret

; Copy BC bytes from bank A, address DE, to HL.
CopyFromBank:
    ld [MBC_ROMB0], a
    call MemCopy
    ld a, [wCurBank]
    ld [MBC_ROMB0], a
    ret

; A = the byte at HL in bank B.
ReadFromBank:
    ld a, b
    ld [MBC_ROMB0], a
    ld b, [hl]
    ld a, [wCurBank]
    ld [MBC_ROMB0], a
    ld a, b
    ret

; ---------------------------------------------------------------- helpers
SetBank:
    ld [wCurBank], a
    ld [MBC_ROMB0], a
    ret

WaitVBlank:
    xor a
    ldh [hVBlank], a
.wait:
    halt
    ldh a, [hVBlank]
    and a
    jr z, .wait
    ret

LcdOff:
    ldh a, [rLCDC]
    bit 7, a
    ret z
.wait:
    ldh a, [rLY]
    cp 144
    jr c, .wait
    xor a
    ldh [rLCDC], a
    ret

ClearOam:
    ld hl, ShadowOAM
    ld bc, 160
    xor a
    jp MemFill

; Hide sprites from HL to the end of the table.
HideFrom:
    ld a, l
    cp LOW(ShadowOAM + 160)
    ret nc
    xor a
    ld [hl+], a
    inc hl
    inc hl
    inc hl
    jr HideFrom

; One 8x8 sprite at HL: screen Y=B, X=C, tile D, attributes E. HL moves on.
Obj8:
    ld a, b
    add a, 16
    ld [hl+], a
    ld a, c
    add a, 8
    ld [hl+], a
    ld a, d
    ld [hl+], a
    ld a, e
    ld [hl+], a
    ret

; Clear tiles and both maps in both VRAM banks (LCD off).
ClearVram:
    ld a, 1
    ldh [rVBK], a
    ld hl, $8000
    ld bc, $2000
    xor a
    call MemFill
    xor a
    ldh [rVBK], a
    ld hl, $8000
    ld bc, $2000
    xor a
    jp MemFill

DmaRoutine:
    ld a, HIGH(ShadowOAM)
    ldh [rDMA], a
    ld a, 80                    ; double speed: twice the wait
.wait:
    dec a
    jr nz, .wait
    ret
DmaRoutineEnd:

; Joypad into wJoyHeld / wJoyPressed / wJoyRep.
ReadJoypad:
    call PadRaw
    ld a, [wJoyHeld]
    cpl
    and b
    ld [wJoyPressed], a
    ld c, a
    ld a, b
    ld [wJoyHeld], a
    ; the d-pad repeats while held: first after 16 frames, then every 4
    ld a, c
    and $F0
    jr z, .held
    ld a, 16
    ld [wRepT], a
    ld a, c
    jr .rep
.held:
    ld a, b
    and $F0
    jr z, .none
    ld hl, wRepT
    dec [hl]
    jr nz, .none
    ld [hl], 4
    ld a, b
    and $F0
    or c
    jr .rep
.none:
    ld a, c
.rep:
    ld [wJoyRep], a
    ld a, c
    and a
    jr z, .idle
    xor a
    ld [wIdle], a
    ld [wIdle + 1], a
    ret
.idle:
    ld hl, wIdle
    inc [hl]
    ret nz
    inc hl
    inc [hl]
    ret

; Forget buttons let go of during screen-off work.
PadReleases:
    call PadRaw
    ld a, [wJoyHeld]
    and b
    ld [wJoyHeld], a
    ret

; B = the buttons down now (d-pad in the high nibble).
PadRaw:
    ld a, $20
    ldh [rP1], a
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]
    cpl
    and $0F
    swap a
    ld b, a
    ld a, $10
    ldh [rP1], a
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]
    cpl
    and $0F
    or b
    ld b, a
    ld a, $30
    ldh [rP1], a
    ret

; A = a random byte (xorshift on wRand).
Rand:
    push hl
    ld hl, wRand
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld a, h
    rra
    ld a, l
    rra
    xor h
    ld h, a
    ld a, l
    rra
    ld a, h
    rra
    xor l
    ld l, a
    xor h
    ld h, a
    ld a, l
    ld [wRand], a
    ld a, h
    ld [wRand + 1], a
    xor l
    pop hl
    ret

; A = a random number below E (E > 0).
RandBelow:
    call Rand
.mod:
    cp e
    ret c
    sub e
    jr .mod

; Copy BC bytes from DE to HL.
MemCopy:
    ld a, b
    or c
    ret z
.loop:
    ld a, [de]
    ld [hl+], a
    inc de
    dec bc
    ld a, b
    or c
    jr nz, .loop
    ret

; Fill BC bytes at HL with A.
MemFill:
    push de
    ld d, a
    ld a, b
    or c
    jr z, .done
.loop:
    ld a, d
    ld [hl+], a
    dec bc
    ld a, b
    or c
    jr nz, .loop
.done:
    pop de
    ret

; Copy BC bytes of tiles from DE to VRAM bank 0 at HL (LCD off).
LoadTiles:
    xor a
    ldh [rVBK], a
    jp MemCopy


; ---------------------------------------------------------------- helpers for the consoles
; Write A (0-99) at HL as decimal, no leading zero; HL moves on. Keeps BC.
DecText:
    push bc
    call Div10
    and a
    jr z, .ones
    add a, "0"
    ld [hl+], a
.ones:
    ld a, b
    add a, "0"
    ld [hl+], a
    pop bc
    ret

; A (0-99) as two digits at HL, then 0. Keeps BC.
Dec2Text:
    push bc
    call Div10
    add a, "0"
    ld [hl+], a
    ld a, b
    add a, "0"
    ld [hl+], a
    xor a
    ld [hl], a
    pop bc
    ret

; Four corner sprites (0-3) round a box: B = top y, C = left x (screen pixels),
; A = the box size - 6 (2 for one tile, 10 for 2x2 tiles), D = the corner tile.
Corners:
    ld [wTmp + 5], a
    ld hl, ShadowOAM
    push bc
    ld a, b
    sub 2
    ld b, a
    ld a, c
    sub 2
    ld c, a
    ld a, [wCornerPal]
    ld e, a
    call Obj8
    pop bc
    push bc
    ld a, b
    sub 2
    ld b, a
    ld a, [wTmp + 5]
    add a, c
    ld c, a
    ld a, [wCornerPal]
    or OAM_XFLIP
    ld e, a
    call Obj8
    pop bc
    push bc
    ld a, [wTmp + 5]
    add a, b
    ld b, a
    ld a, c
    sub 2
    ld c, a
    ld a, [wCornerPal]
    or OAM_YFLIP
    ld e, a
    call Obj8
    pop bc
    ld a, [wTmp + 5]
    add a, b
    ld b, a
    ld a, [wTmp + 5]
    add a, c
    ld c, a
    ld a, [wCornerPal]
    or OAM_XFLIP | OAM_YFLIP
    ld e, a
    jp Obj8

; HL = HL * A (8-bit A, 16-bit result, HL < 256). Keeps BC.
MulHL:
    push bc
    ld b, a
    ld d, h
    ld e, l
    ld hl, 0
    and a
    jr z, .done
.l:
    add hl, de
    dec b
    jr nz, .l
.done:
    pop bc
    ret

; HL = a random number below DE (DE > 0, below 512).
Rand16Below:
.again:
    call Rand
    ld l, a
    call Rand
    and 1
    ld h, a
    ld a, l
    sub e
    ld a, h
    sbc a, d
    jr nc, .again
    ret

; 16-bit seconds at HL (pointer to the counter): one more, stopping at 65535.
SecsTick:
    inc [hl]
    ret nz
    inc hl
    inc [hl]
    ret nz
    ld a, $FF
    ld [hl-], a
    ld [hl], a
    ret

; Carry set if the 16-bit value at DE is better (lower, and not 0) than the
; one at HL, or HL holds 0 (no best yet).
BetterTime:
    ld a, [hl+]
    ld c, a
    ld a, [hl-]
    ld b, a
    or c
    scf
    ret z
    ld a, [de]
    sub c
    inc de
    ld a, [de]
    dec de
    sbc a, b
    ret

INCLUDE "sound.asm"
INCLUDE "save.asm"
INCLUDE "gen/kernel.inc"

SECTION "Fade table", ROM0[$3E00]
INCLUDE "gen/fade.inc"

SECTION "Screens", ROMX[$4000], BANK[1]
INCLUDE "title.asm"
INCLUDE "menu.asm"
INCLUDE "gen/bank1.inc"

INCLUDE "gen/games.inc"
