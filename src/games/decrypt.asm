; decrypt.asm - Decrypt: break a 4-symbol code from 6 symbols in 10 tries.
;
; Setup (wDcMode 0): Standard (no symbol twice in the code) or Hard (repeats).
; Play: Left/Right picks a slot, Up/Down changes its symbol, A sends the try,
; B clears the slot, Start pauses. Each try gets a solid mark per symbol in
; the right place and a hollow one per right symbol in the wrong place.
; A new try starts as a copy of the last one.

    jp DcEnter
    jp DcUpdate
    jp DcStatus

DEF DC_SCORE EQU wScores + 16   ; broken (2 bytes), fewest tries Standard, Hard
DEF DC_ROW0  EQU 3

SECTION "Decrypt RAM", WRAM0[$D000]
wDcCode:: ds 4
wDcGuess:: ds 40
wDcRow:: ds 1
wDcSlot:: ds 1
wDcMode:: ds 1
wDcHard:: ds 1
wDcEnd:: ds 1
wDcPause:: ds 1
wDcExact:: ds 1
wDcPart:: ds 1
wDcNewBest:: ds 1
wDcT:: ds 16
wDcBuf:: ds 24

SECTION "Decrypt code", ROMX, BANK[DECRYPT_BANK]

DcStatus:
    ld hl, wStatusBuf
    ld de, TxtDcBroken
.c:
    ld a, [de]
    and a
    jr z, .n
    ld [hl+], a
    inc de
    jr .c
.n:
    ld a, [DC_SCORE + 1]
    and a
    ld a, 99
    jr nz, .p
    ld a, [DC_SCORE]
    cp 100
    jr c, .p
    ld a, 99
.p:
    call DecText
    xor a
    ld [hl], a
    ret

DcEnter:
    ld hl, $8000
    ld de, DcTiles
    ld bc, DcTilesEnd - DcTiles
    call LoadTiles
    ld de, DcPals
    xor a
    ld b, 8
    call SetPals
    ld de, DcObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, [wDcMode]
    and a
    jp nz, DcPlayEnter
    jp DcSetupEnter

DcUpdate:
    ld a, [wDcMode]
    and a
    jp z, DcSetupUpdate
    jp DcPlayUpdate

; ---------------------------------------------------------------- setup
DcSetupEnter:
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 1 * 256 + 1
    ld de, TxtDcTitle
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 15 * 256 + 3
    ld de, TxtDcBest
    call PutText
    ld bc, 1 * 256 + 11
    ld de, TxtDcHelp1
    call PutText
    ld bc, 1 * 256 + 12
    ld de, TxtDcHelp2
    call PutText
    ld bc, 1 * 256 + 13
    ld de, TxtDcHelp3
    call PutText
    ld bc, 1 * 256 + 14
    ld de, TxtDcHelp4
    call PutText
    ld bc, 1 * 256 + 17
    ld de, TxtDcSel
    call PutText
    xor a
    call DcSetupLine
    ld a, 1
    jp DcSetupLine

; Mode A's lines (rows 4-5 or 7-8).
DcSetupLine:
    ld [wDcT], a
    ld b, a
    add a, a
    add a, b
    add a, 4
    ld c, a
    ld [wDcT + 1], a
    ld a, [wDcHard]
    cp b
    ld a, $08 | 0
    jr nz, .a
    ld a, $08 | 7
.a:
    ld [wTextAttr], a
    ld a, [wDcT]
    and a
    ld de, TxtDcStd
    jr z, .n
    ld de, TxtDcHard
.n:
    ld b, 2
    call PutText
    ; pointer
    ld a, [wDcT]
    ld b, a
    ld a, [wDcHard]
    cp b
    ld a, "@" - 32
    jr z, .p
    xor a
.p:
    push af
    ld a, [wDcT + 1]
    ld c, a
    pop af
    ld b, 0
    ld e, $08 | 7
    call PutTile
    ; best
    ld a, $08 | 0
    ld [wTextAttr], a
    ld hl, DC_SCORE + 2
    ld a, [wDcT]
    add a, l
    ld l, a
    ld a, [hl]
    and a
    jr nz, .num
    ld de, TxtDcNone
    jr .pb
.num:
    ld hl, wDcBuf
    call DecText
    xor a
    ld [hl], a
    ld de, wDcBuf
.pb:
    ld a, [wDcT + 1]
    ld c, a
    ld b, 16
    call PutText
    ; help line
    ld a, [wDcT]
    and a
    ld de, TxtDcStdHelp
    jr z, .h
    ld de, TxtDcHardHelp
.h:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [wDcT + 1]
    inc a
    ld c, a
    ld b, 2
    jp PutText

DcSetupUpdate:
    ld a, [wJoyRep]
    and PAD_UP | PAD_DOWN
    jr z, .keys
    ld a, [wDcHard]
    xor 1
    ld [wDcHard], a
    xor a
    call DcSetupLine
    ld a, 1
    call DcSetupLine
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, 1
    ld [wDcMode], a
    ld [wGameSwap], a
    ld hl, SfxOpen
    jp SfxPlay
.b:
    ld a, [wJoyPressed]
    and PAD_B
    ret z
    ld a, 1
    ld [wGameExit], a
    ld hl, SfxBack
    jp SfxPlay

; ---------------------------------------------------------------- play
DcPlayEnter:
    call DcNew
    jp DcCursor

DcNew:
    ld hl, wDcGuess
    ld bc, 40
    xor a
    call MemFill
    xor a
    ld [wDcRow], a
    ld [wDcSlot], a
    ld [wDcEnd], a
    ld [wDcPause], a
    ld [wDcNewBest], a
    ; the code
    xor a
    ld [wDcT + 7], a
.code:
    ld e, 6
    call RandBelow
    inc a
    ld c, a
    ld a, [wDcHard]
    and a
    jr nz, .ok
    ld a, [wDcT + 7]
    and a
    jr z, .ok
    ld b, a
    ld hl, wDcCode
.chk:
    ld a, [hl+]
    cp c
    jr z, .code
    dec b
    jr nz, .chk
.ok:
    ld a, [wDcT + 7]
    ld e, a
    ld d, 0
    ld hl, wDcCode
    add hl, de
    ld [hl], c
    inc a
    ld [wDcT + 7], a
    cp 4
    jr c, .code
    call DcDrawAll
    jp DcBar

; Every try's row: number, symbols, marks.
DcDrawAll:
    call DcTopBar
    jr DcDrawRows

; Rows 0-1: the name and the mode.
DcTopBar:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtDcBlank
    call PutText
    ld bc, 0 * 256 + 1
    ld de, TxtDcBlank
    call PutText
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 1 * 256 + 0
    ld de, TxtDcTitle
    call PutText
    inc b
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [wDcHard]
    and a
    ld de, TxtDcStd
    jr z, .m
    ld de, TxtDcHard
.m:
    jp PutText

DcDrawRows:
    xor a
.rows:
    push af
    call DcDrawRow
    pop af
    inc a
    cp 10
    jr c, .rows
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 1 * 256 + 15
    ld de, TxtDcKeys1
    call PutText
    ld bc, 1 * 256 + 16
    ld de, TxtDcKeys2
    call PutText
    ld bc, 1 * 256 + 17
    ld de, TxtDcKeys3
    jp PutText

; Row A: its number and its four slots (and marks if sent).
DcDrawRow:
    ld [wDcT + 2], a
    add a, DC_ROW0
    ld c, a
    ld [wDcT + 3], a
    ; number, dim unless it's the current try
    ld a, [wDcT + 2]
    inc a
    ld hl, wDcBuf
    call DecText
    xor a
    ld [hl], a
    ld a, [wDcRow]
    ld b, a
    ld a, [wDcT + 2]
    cp b
    ld a, $08 | 0
    jr nz, .na
    ld a, $08 | 7
.na:
    ld [wTextAttr], a
    ld b, 1
    ld a, [wDcT + 2]
    cp 9
    jr nc, .two
    ld b, 2
.two:
    ld de, wDcBuf
    call PutText
    ; slots
    ld a, [wDcT + 2]
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, wDcGuess
    add hl, de
    ld b, 5
.slot:
    ld a, [hl+]
    push hl
    and a
    jr nz, .sym
    ; empty: an outline on rows still to come, nothing on rows past
    ld e, 0
    ld a, DC_T_SLOT
    jr .put
.sym:
    ld e, a                     ; palette = symbol
    add a, DC_T_SYM - 1
.put:
    push bc
    ld d, a
    ld a, [wDcT + 3]
    ld c, a
    ld a, d
    call PutTile
    pop bc
    pop hl
    inc b
    inc b
    ld a, b
    cp 13
    jr c, .slot
    ret

; The marks for row A from wDcExact / wDcPart.
DcDrawPegs:
    add a, DC_ROW0
    ld c, a
    ld a, [wDcExact]
    ld b, a
    add a, a
    add a, a
    add a, b                    ; * 5
    ld b, a
    ld a, [wDcPart]
    add a, b
    add a, DC_T_PEG
    ld b, 14
    ld e, 0
    jp PutTile

DcBar:
    ret

DcCursor:
    ld a, [wDcEnd]
    and a
    jr nz, .hide
    ld a, [wDcPause]
    and a
    jr nz, .hide
    ld a, [wDcRow]
    add a, DC_ROW0
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [wDcSlot]
    add a, a
    add a, 5
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, 2
    ld d, DC_T_CUR
    jp Corners
.hide:
    ld hl, ShadowOAM
    jp HideFrom

; HL = the current slot.
DcSlotPtr:
    ld a, [wDcRow]
    add a, a
    add a, a
    ld hl, wDcSlot
    add a, [hl]
    ld e, a
    ld d, 0
    ld hl, wDcGuess
    add hl, de
    ret

DcPlayUpdate:
    ld a, [wDcEnd]
    and a
    jp nz, DcEndUpdate
    ld a, [wDcPause]
    and a
    jp nz, DcPauseUpdate
    ld a, [wJoyPressed]
    bit 3, a
    jp nz, DcPauseOpen
    ld a, [wJoyRep]
    ld b, a
    and PAD_LEFT | PAD_RIGHT
    jr z, .ud
    ld a, [wDcSlot]
    bit 4, b
    jr z, .l
    inc a
.l:
    bit 5, b
    jr z, .s
    dec a
.s:
    and 3
    ld [wDcSlot], a
    ld hl, SfxMove
    call SfxPlay
    jp DcCursor
.ud:
    ld a, b
    and PAD_UP | PAD_DOWN
    jr z, .keys
    call DcSlotPtr
    ld a, [hl]
    bit 6, b
    jr z, .dn
    inc a
    cp 7
    jr c, .set
    ld a, 1
    jr .set
.dn:
    dec a
    jr z, .wrap
    bit 7, a
    jr z, .set
.wrap:
    ld a, 6
.set:
    ld [hl], a
    ld a, [wDcRow]
    call DcDrawRow
    ld a, $42
    call SfxDrum
    jp DcCursor
.keys:
    ld a, [wJoyPressed]
    bit 1, a
    jr z, .a
    call DcSlotPtr
    xor a
    ld [hl], a
    ld a, [wDcRow]
    call DcDrawRow
    ld hl, SfxErase
    jp SfxPlay
.a:
    bit 0, a
    jp z, DcCursor
    ; every slot filled?
    ld a, [wDcRow]
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, wDcGuess
    add hl, de
    ld b, 4
.f:
    ld a, [hl+]
    and a
    jr z, .nope
    dec b
    jr nz, .f
    call DcScore
    ld a, [wDcRow]
    call DcDrawPegs
    ld a, [wDcExact]
    cp 4
    jp z, DcWin
    ld a, [wDcRow]
    cp 9
    jp z, DcLose
    ; next try: a copy of this one
    ld a, [wDcRow]
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, wDcGuess
    add hl, de
    ld d, h
    ld e, l
    ld bc, 4
    add hl, bc
    call MemCopy
    ld hl, wDcRow
    inc [hl]
    ld a, [hl]
    dec a
    call DcDrawRow              ; the old row's number goes dim
    ld a, [wDcRow]
    call DcDrawRow
    ld hl, SfxLine
    call SfxPlay
    jp DcCursor
.nope:
    ld hl, SfxNope
    jp SfxPlay

; wDcExact / wDcPart for the current try.
DcScore:
    ld a, [wDcRow]
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, wDcGuess
    add hl, de
    ld de, wDcCode
    ld b, 4
    ld c, 0
.ex:
    ld a, [de]
    cp [hl]
    jr nz, .nx
    inc c
.nx:
    inc hl
    inc de
    dec b
    jr nz, .ex
    ld a, c
    ld [wDcExact], a
    ; matches by symbol: sum of min(count in try, count in code)
    ld c, 0
    ld a, 1
.sym:
    ld [wDcT + 4], a
    ld hl, wDcCode
    call DcCount
    ld [wDcT + 5], a
    ld a, [wDcRow]
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, wDcGuess
    add hl, de
    ld a, [wDcT + 4]
    call DcCount
    ld b, a
    ld a, [wDcT + 5]
    cp b
    jr c, .min
    ld a, b
.min:
    add a, c
    ld c, a
    ld a, [wDcT + 4]
    inc a
    cp 7
    jr c, .sym
    ld a, [wDcExact]
    ld b, a
    ld a, c
    sub b
    ld [wDcPart], a
    ret

; A = how many of the 4 bytes at HL equal wDcT+4. Keeps C.
DcCount:
    ld a, [wDcT + 4]
    ld e, a
    ld b, 4
    ld d, 0
.l:
    ld a, [hl+]
    cp e
    jr nz, .n
    inc d
.n:
    dec b
    jr nz, .l
    ld a, d
    ret

DcWin:
    ld a, 1
    ld [wDcEnd], a
    ld hl, SfxSolved
    call SfxPlay
    ld hl, DC_SCORE
    inc [hl]
    jr nz, .b
    inc hl
    inc [hl]
.b:
    ld a, [wDcHard]
    ld e, a
    ld d, 0
    ld hl, DC_SCORE + 2
    add hl, de
    ld a, [wDcRow]
    inc a
    ld b, a
    ld a, [hl]
    and a
    jr z, .new
    cp b
    jr c, .save
    jr z, .save
.new:
    ld [hl], b
    ld a, 1
    ld [wDcNewBest], a
.save:
    call SaveGame
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtDcWon
    call PutText
    ld a, [wDcRow]
    inc a
    ld hl, wDcBuf
    call DecText
    ld de, TxtDcInTries
.cp:
    ld a, [de]
    ld [hl+], a
    inc de
    and a
    jr nz, .cp
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 13 * 256 + 0
    ld de, wDcBuf
    call PutText
    jr DcEndBar

DcLose:
    ld a, 2
    ld [wDcEnd], a
    ld hl, SfxNope
    call SfxPlay
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtDcLost
    call PutText
    ld hl, wDcCode
    ld b, 11
.show:
    ld a, [hl+]
    push hl
    ld e, a
    add a, DC_T_SYM - 1
    ld c, 0
    push bc
    call PutTile
    pop bc
    pop hl
    inc b
    inc b
    ld a, b
    cp 19
    jr c, .show
DcEndBar:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 1
    ld de, TxtDcEnd
    call PutText
    jp DcCursor

DcEndUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    call DcNew
    jp DcCursor
.b:
    ld a, [wJoyPressed]
    and PAD_B
    ret z
DcToSetup:
    xor a
    ld [wDcMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

DcPauseOpen:
    ld a, 1
    ld [wDcPause], a
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtDcPause1
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 1
    ld de, TxtDcPause2
    call PutText
    call DcCursor
    ld hl, SfxPause
    jp SfxPlay

DcPauseUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .sel
    xor a
    ld [wDcPause], a
    call DcTopBar
.c:
    call DcCursor
    ld hl, SfxPause
    jp SfxPlay
.sel:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .b
    xor a
    ld [wDcPause], a
    call DcNew
    jp DcCursor
.b:
    bit 1, a
    ret z
    jp DcToSetup
