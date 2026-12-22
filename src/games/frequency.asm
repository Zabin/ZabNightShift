; frequency.asm - Frequency Plan: channels 1-6 in a 6x6 grid, none twice in a
; row, a column or a 2x3 sector.
;
; List (wFqMode 0): the pack's plans; Select the next pack, A opens, B menu.
; Board (wFqMode 1): the d-pad moves; A sets the pen channel (again clears
; it); B notes the pen channel in an empty cell; Select (tap) moves the pen
; on, Select held with Left/Right moves it either way; Start pauses.
; Channels that clash turn red; cells holding the pen channel light up.
; Quitting keeps the grid: opening the same plan again carries on.

    jp FqEnter
    jp FqUpdate
    jp FqStatus

DEF FQ_SCORE EQU wScores2 + 0   ; solved bits (6 bytes), then best time per plan (2 each)
DEF FQ_BEST  EQU FQ_SCORE + 6
DEF FQ_GX    EQU 1              ; the grid's top-left tile
DEF FQ_GY    EQU 3

SECTION "Frequency RAM", WRAM0[$D000]
wFqCell:: ds 36                 ; channel 0-6
wFqNote:: ds 36                 ; bit k: channel k+1 noted
wFqSol:: ds 36                  ; the answer, | $80 for a given
wFqBad:: ds 36                  ; 1: clashes with a peer
wFqInit:: ds 1
wFqMode:: ds 1
wFqPack:: ds 1
wFqSel:: ds 1                   ; position in the pack
wFqPuz:: ds 1
wFqFirst:: ds 1
wFqCount:: ds 1
wFqEven:: ds 1                  ; 1: the even band pack
wFqName:: ds 2
wFqCX:: ds 1
wFqCY:: ds 1
wFqPen:: ds 1
wFqDone:: ds 1
wFqPause:: ds 1
wFqFrames:: ds 1
wFqSecs:: ds 2
wFqNewBest:: ds 1
wFqResPuz:: ds 1                ; the plan whose grid is kept ($FF none)
wFqSelHeld:: ds 1
wFqSelUsed:: ds 1
wFqFilled:: ds 1
wFqT:: ds 8
wFqBuf:: ds 24

SECTION "Frequency code", ROMX, BANK[FREQUENCY_BANK]

; ---------------------------------------------------------------- status
FqStatus:
    call FqSolvedCount
    ld c, a
    ld hl, wStatusBuf
    ld de, TxtFqFiled
.c:
    ld a, [de]
    and a
    jr z, .n
    ld [hl+], a
    inc de
    jr .c
.n:
    ld a, c
    call DecText
    ld de, TxtFqOf
.c2:
    ld a, [de]
    ld [hl+], a
    inc de
    and a
    jr nz, .c2
    ret

; A = plans solved.
FqSolvedCount:
    ld hl, FQ_SCORE
    ld b, 6
    ld c, 0
.byte:
    ld a, [hl+]
    ld d, 8
.bit:
    rrca
    jr nc, .z
    inc c
.z:
    dec d
    jr nz, .bit
    dec b
    jr nz, .byte
    ld a, c
    ret

; HL = the solved byte of plan A, B = its bit mask.
FqSolvedBit:
    ld c, a
    srl a
    srl a
    srl a
    ld e, a
    ld d, 0
    ld hl, FQ_SCORE
    add hl, de
    ld a, c
    and 7
    ld b, 1
.s:
    and a
    ret z
    sla b
    dec a
    jr .s

; NZ if plan A is solved.
FqIsSolved:
    call FqSolvedBit
    ld a, [hl]
    and b
    ret

; HL = the best time of plan A.
FqBestPtr:
    ld l, a
    ld h, 0
    add hl, hl
    ld de, FQ_BEST
    add hl, de
    ret

; ---------------------------------------------------------------- entering
FqEnter:
    ld hl, $8000
    ld de, FqTiles
    ld bc, FqTilesEnd - FqTiles
    call LoadTiles
    ld de, FqPals
    xor a
    ld b, 8
    call SetPals
    ld de, FqObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, [wFqInit]
    and a
    jr nz, .go
    inc a
    ld [wFqInit], a
    ld a, $FF
    ld [wFqResPuz], a
    ld a, 1
    ld [wFqPen], a
    call ShiftPuz               ; a Full Shift: straight to its task
    jr nc, .go
    ld [wFqPuz], a
    ld [wFqSel], a
    ld a, 1
    ld [wFqMode], a
.go:
    call FqPackInfo
    ld a, [wFqMode]
    and a
    jp nz, FqBoardEnter
    jp FqListEnter

FqUpdate:
    ld a, [wFqMode]
    and a
    jp z, FqListUpdate
    jp FqBoardUpdate

FqPackInfo:
    ld a, [wFqPack]
    ld l, a
    add a, a
    add a, a
    add a, l                    ; * 5
    ld e, a
    ld d, 0
    ld hl, FqPacks
    add hl, de
    ld a, [hl+]
    ld [wFqFirst], a
    ld a, [hl+]
    ld [wFqCount], a
    ld a, [hl+]
    ld [wFqEven], a
    ld a, [hl+]
    ld [wFqName], a
    ld a, [hl]
    ld [wFqName + 1], a
    ret

; Text DE at column B, row C in palette A.
FqText:
    or $08
    ld [wTextAttr], a
    push af
    call PutText
    pop af
    ret

; ---------------------------------------------------------------- the list
FqListEnter:
    ld hl, ShadowOAM
    call HideFrom
    ld a, 1
    ld bc, 1 * 256 + 1
    ld de, TxtFqTitle
    call FqText
    xor a
    ld bc, 0 * 256 + 17
    ld de, TxtFqListFoot
    call FqText
    jp FqListDraw

FqListDraw:
    xor a
    ld [wTextAttr], a
    ld bc, 0 * 256 + 3
    ld de, 20 * 256 + 13
    call FillBox
    ld a, [wFqName]
    ld e, a
    ld a, [wFqName + 1]
    ld d, a
    xor a
    ld bc, 1 * 256 + 3
    call FqText
    ; FILED n/40
    call FqStatus
    ld a, 7
    ld bc, 1 * 256 + 13
    ld de, wStatusBuf
    call FqText
    xor a
.each:
    push af
    call FqListItem
    pop af
    inc a
    ld hl, wFqCount
    cp [hl]
    jr c, .each
    jp FqListBest

; Slot A of the pack: its number, amber if solved, a pointer if selected.
FqListItem:
    ld [wFqT], a
    and 3
    add a, a
    add a, a
    add a, 3
    ld [wFqT + 1], a            ; column
    ld a, [wFqT]
    srl a
    srl a
    add a, a
    add a, 5
    ld [wFqT + 2], a            ; row
    ld a, [wFqT]
    inc a
    ld hl, wFqBuf
    call Dec2Text
    ld a, [wFqFirst]
    ld b, a
    ld a, [wFqT]
    add a, b
    call FqIsSolved
    ld a, 7
    jr z, .p
    ld a, 1
.p:
    push af
    ld a, [wFqT + 1]
    ld b, a
    ld a, [wFqT + 2]
    ld c, a
    pop af
    ld de, wFqBuf
    call FqText
    ; pointer
    ld a, [wFqT + 1]
    dec a
    ld b, a
    ld a, [wFqT + 2]
    ld c, a
    ld a, [wFqSel]
    ld hl, wFqT
    cp [hl]
    ld a, "@" - 32
    jr z, .put
    xor a
.put:
    ld e, $08 | 1
    jp PutTile

; Row 15: the selected plan's best time.
FqListBest:
    ld a, [wFqFirst]
    ld b, a
    ld a, [wFqSel]
    add a, b
    call FqBestPtr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    or h
    jr nz, .time
    xor a
    ld bc, 1 * 256 + 15
    ld de, TxtFqNotFiled
    call FqText
    ld bc, 11 * 256 + 15
    ld de, TxtFqBlank + 11
    jp FqText
.time:
    push hl
    xor a
    ld bc, 1 * 256 + 15
    ld de, TxtFqBest
    call FqText
    ld a, " " - 32
    ld e, $08
    call PutTile
    xor a
    ld a, $08 | 1
    ld [wTextAttr], a
    pop hl
    ld bc, 6 * 256 + 15
    jp PutTime

FqListUpdate:
    ld a, [wJoyRep]
    and $F0
    jr z, .keys
    ld b, a
    ld a, [wFqSel]
    ld [wFqT + 3], a
    bit 4, b
    jr z, .l
    inc a
.l:
    bit 5, b
    jr z, .u
    dec a
.u:
    bit 6, b
    jr z, .d
    sub 4
.d:
    bit 7, b
    jr z, .clamp
    add a, 4
.clamp:
    bit 7, a
    jr nz, .keys                ; off the top: stay
    ld hl, wFqCount
    cp [hl]
    jr nc, .keys                ; off the end: stay
    ld [wFqSel], a
    ld a, [wFqT + 3]
    call FqListItem
    ld a, [wFqSel]
    call FqListItem
    call FqListBest
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    bit 2, a                    ; Select: the next pack
    jr z, .a
    ld a, [wFqPack]
    inc a
    cp FQ_PACKS
    jr c, .pk
    xor a
.pk:
    ld [wFqPack], a
    xor a
    ld [wFqSel], a
    call FqPackInfo
    call FqListDraw
    ld hl, SfxMove
    jp SfxPlay
.a:
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wFqFirst]
    ld b, a
    ld a, [wFqSel]
    add a, b
    ld [wFqPuz], a
    ld a, 1
    ld [wFqMode], a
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

; ---------------------------------------------------------------- the board
FqBoardEnter:
    ld a, [wFqResPuz]
    ld b, a
    ld a, [wFqPuz]
    cp b
    jr z, .kept
    ld [wFqResPuz], a
    call FqLoad
.kept:
    xor a
    ld [wFqDone], a
    ld [wFqPause], a
    ld [wFqNewBest], a
    ld [wFqSelHeld], a
    call FqCheck
    ld a, 1
    ld bc, 1 * 256 + 1
    ld de, TxtFqTitle
    call FqText
    ld a, 7
    ld bc, 14 * 256 + 3
    ld de, TxtFqPlan
    call FqText
    ld bc, 14 * 256 + 6
    ld de, TxtFqTime
    call FqText
    ld bc, 14 * 256 + 9
    ld de, TxtFqPen
    call FqText
    ld bc, 14 * 256 + 13
    ld de, TxtFqBest
    call FqText
    ; plan number
    ld a, [wFqSel]
    inc a
    ld hl, wFqBuf
    call Dec2Text
    xor a
    ld bc, 14 * 256 + 4
    ld de, wFqBuf
    call FqText
    ; best
    ld a, [wFqPuz]
    call FqBestPtr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    or h
    jr nz, .bt
    ld a, 7
    ld bc, 14 * 256 + 14
    ld de, TxtFqNone
    call FqText
    jr .help
.bt:
    ld a, $08 | 1
    ld [wTextAttr], a
    ld bc, 14 * 256 + 14
    call PutTime
.help:
    call FqHelp
    ld a, [wFqEven]
    and a
    jr z, .draw
    xor a
    ld bc, 1 * 256 + 15
    ld de, TxtFqEven
    call FqText
.draw:
    call FqDrawAll
    call FqDrawPen
    call FqDrawTime
    jp FqCursor

; A fresh grid for plan wFqPuz.
FqLoad:
    ld a, [wFqPuz]
    ld l, a
    ld h, 0
    ld a, 36
    call MulHL
    ld de, FqData
    add hl, de
    ld d, h
    ld e, l
    ld hl, wFqSol
    ld bc, 36
    call MemCopy
FqReset:
    ld hl, wFqSol
    ld de, wFqCell
    ld b, 36
.c:
    ld a, [hl+]
    bit 7, a
    jr nz, .g
    xor a
.g:
    and 7
    ld [de], a
    inc de
    dec b
    jr nz, .c
    ld hl, wFqNote
    ld bc, 36
    xor a
    call MemFill
    xor a
    ld [wFqSecs], a
    ld [wFqSecs + 1], a
    ld [wFqFrames], a
    ld [wFqCX], a
    ld [wFqCY], a
    ret

; Rows 16-17: the keys.
FqHelp:
    xor a
    ld bc, 0 * 256 + 16
    ld de, TxtFqBlank
    call FqText
    ld bc, 0 * 256 + 17
    ld de, TxtFqBlank
    call FqText
    ld a, 7
    ld bc, 0 * 256 + 16
    ld de, TxtFqKeys1
    call FqText
    ld bc, 0 * 256 + 17
    ld de, TxtFqKeys2
    jp FqText

FqDrawTime:
    ld a, $08
    ld [wTextAttr], a
    ld a, [wFqSecs]
    ld l, a
    ld a, [wFqSecs + 1]
    ld h, a
    ld bc, 14 * 256 + 7
    jp PutTime

; The pen channel as a big cell at columns 15-16, rows 10-11.
FqDrawPen:
    ld a, [wFqPen]
    swap a                      ; * 16
    add a, FQ_T_DIG + 3         ; corner 0, both edges thick
    ld [wFqT + 6], a
    ld e, 1
    ld bc, 15 * 256 + 10
    call PutTile
    ld a, [wFqT + 6]
    add a, 4
    inc b
    call PutTile
    ld a, [wFqT + 6]
    add a, 8
    dec b
    inc c
    call PutTile
    ld a, [wFqT + 6]
    add a, 12
    inc b
    jp PutTile

FqDrawAll:
    xor a
.l:
    push af
    call FqDrawCell
    pop af
    inc a
    cp 36
    jr c, .l
    ret

; B = the column (0-5), C = the row (0-5) of cell A.
FqRowCol:
    ld b, a
    ld c, 0
.l:
    ld a, b
    cp 6
    ret c
    sub 6
    ld b, a
    inc c
    jr .l

; Draw cell A: its four tiles and its palette.
FqDrawCell:
    ld [wFqT], a
    ; HL = its corner flags
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, FqCorner
    add hl, de
    push hl
    ; the palette
    ld a, [wFqT]
    ld e, a
    ld d, 0
    ld hl, wFqCell
    add hl, de
    ld b, [hl]                  ; channel
    ld hl, wFqSol
    add hl, de
    ld c, [hl]                  ; answer | given
    ld hl, wFqBad
    add hl, de
    ld a, b
    and a
    jr z, .notbad
    ld a, [hl]
    and a
    ld a, 2
    jr nz, .pal
    ld a, [wFqPen]
    cp b
    jr nz, .notbad
    ld a, 3
    bit 7, c
    jr z, .pal
    inc a
    jr .pal
.notbad:
    ld a, [wFqEven]
    and a
    jr z, .plain
    bit 0, c                    ; an even answer: shaded
    jr nz, .plain
    ld a, 5
    bit 7, c
    jr z, .pal
    inc a
    jr .pal
.plain:
    xor a
    bit 7, c
    jr z, .pal
    inc a
.pal:
    ld [wFqT + 1], a
    ; the four tile numbers into wFqT+2..5
    ld a, b
    and a
    jr z, .notes
    swap a
    add a, FQ_T_DIG
    ld b, a
    ld c, a
    ld d, a
    ld e, a
    jr .tiles
.notes:
    ld hl, wFqNote
    ld a, [wFqT]
    add a, l
    ld l, a
    jr nc, .n1
    inc h
.n1:
    ld a, [hl]
    ld [wFqT + 6], a
    and 3
    call FqNoteBase
    ld b, a
    ld a, [wFqT + 6]
    rrca
    and 3
    call FqNoteBase
    ld c, a
    ld a, [wFqT + 6]
    rrca
    rrca
    rrca
    and 3
    call FqNoteBase
    ld d, a
    ld a, [wFqT + 6]
    swap a
    and 3
    call FqNoteBase
    ld e, a
.tiles:
    pop hl                      ; corner flags
    ld a, [hl+]
    add a, b
    ld [wFqT + 2], a
    ld a, [hl+]
    add a, c
    ld [wFqT + 3], a
    ld a, [hl+]
    add a, d
    ld [wFqT + 4], a
    ld a, [hl]
    add a, e
    ld [wFqT + 5], a
    ; place them
    ld a, [wFqT]
    call FqRowCol
    ld a, b
    add a, a
    add a, FQ_GX
    ld b, a
    ld a, c
    add a, a
    add a, FQ_GY
    ld c, a
    ld a, [wFqT + 1]
    ld e, a
    ld a, [wFqT + 2]
    call PutTile
    inc b
    ld a, [wFqT + 3]
    call PutTile
    dec b
    inc c
    ld a, [wFqT + 4]
    call PutTile
    inc b
    ld a, [wFqT + 5]
    jp PutTile

; A = the base tile for a corner's note combo A (0 = an empty cell).
FqNoteBase:
    and a
    jr nz, .n
    ld a, FQ_T_DIG
    ret
.n:
    dec a
    swap a
    add a, FQ_T_NOTE
    ret

; Mark the clashes in wFqBad; count filled cells in wFqFilled.
; Z set (and carry clear) when every cell is filled and nothing clashes.
FqCheck:
    xor a
    ld [wFqFilled], a
    ld [wFqT + 7], a            ; clashes
    ld hl, FqPeers
    ld bc, 0                    ; B = the cell
.cell:
    push hl
    ld hl, wFqCell
    ld a, l
    add a, b
    ld l, a
    jr nc, .h
    inc h
.h:
    ld a, [hl]
    pop hl
    ld d, a                     ; its channel
    ld c, 0                     ; clash
    and a
    jr z, .empty
    push hl
    ld a, [wFqFilled]
    inc a
    ld [wFqFilled], a
    ld e, 12
.peer:
    push hl
    ld a, [hl]
    ld hl, wFqCell
    add a, l
    ld l, a
    jr nc, .h2
    inc h
.h2:
    ld a, [hl]
    pop hl
    inc hl
    cp d
    jr nz, .np
    ld c, 1
.np:
    dec e
    jr nz, .peer
    pop hl
.empty:
    push hl
    ld hl, wFqBad
    ld a, l
    add a, b
    ld l, a
    jr nc, .h3
    inc h
.h3:
    ld [hl], c
    pop hl
    ld a, c
    and a
    jr z, .ok
    ld a, 1
    ld [wFqT + 7], a
.ok:
    ld de, 12
    add hl, de
    inc b
    ld a, b
    cp 36
    jr c, .cell
    ld a, [wFqFilled]
    cp 36
    ret nz
    ld a, [wFqT + 7]
    and a
    ret

; The cursor's index in A.
FqCurIndex:
    ld a, [wFqCY]
    ld b, a
    add a, a
    add a, b
    add a, a                    ; * 6
    ld b, a
    ld a, [wFqCX]
    add a, b
    ret

FqCursor:
    ld a, [wFqDone]
    and a
    jr nz, .hide
    ld a, [wFqPause]
    and a
    jr nz, .hide
    ld a, [wFqCY]
    add a, a
    add a, FQ_GY
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [wFqCX]
    add a, a
    add a, FQ_GX
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, 10
    ld d, FQ_T_CUR
    jp Corners
.hide:
    ld hl, ShadowOAM
    jp HideFrom

FqBoardUpdate:
    ld a, [wFqDone]
    and a
    jp nz, FqDoneUpdate
    ld a, [wFqPause]
    and a
    jp nz, FqPauseUpdate
    ; the clock
    ld hl, wFqFrames
    inc [hl]
    ld a, [hl]
    cp 60
    jr c, .keys
    xor a
    ld [hl], a
    ld hl, wFqSecs
    call SecsTick
    call FqDrawTime
.keys:
    ld a, [wJoyPressed]
    bit 3, a
    jp nz, FqPauseOpen
    ; Select: held with Left/Right turns the pen; a tap moves it on
    ld a, [wJoyHeld]
    bit 2, a
    jr z, .selup
    ld a, [wFqSelHeld]
    and a
    jr nz, .held
    ld a, 1
    ld [wFqSelHeld], a
    xor a
    ld [wFqSelUsed], a
.held:
    ld a, [wJoyRep]
    and PAD_LEFT | PAD_RIGHT
    jp z, FqCursor
    ld b, a
    ld a, 1
    ld [wFqSelUsed], a
    ld a, [wFqPen]
    bit 4, b
    jr z, .pl
    inc a
    cp 7
    jr c, .pset
    ld a, 1
    jr .pset
.pl:
    dec a
    jr nz, .pset
    ld a, 6
    jr .pset
.selup:
    ld a, [wFqSelHeld]
    and a
    jr z, .move
    xor a
    ld [wFqSelHeld], a
    ld a, [wFqSelUsed]
    and a
    jr nz, .move
    ld a, [wFqPen]
    inc a
    cp 7
    jr c, .pset
    ld a, 1
.pset:
    ld [wFqPen], a
    call FqDrawPen
    call FqDrawAll
    ld hl, SfxMove
    call SfxPlay
    jp FqCursor
.move:
    ld a, [wJoyRep]
    and $F0
    jr z, .ab
    ld b, a
    ld a, [wFqCX]
    bit 4, b
    jr z, .ml
    inc a
.ml:
    bit 5, b
    jr z, .mx
    dec a
.mx:
    call FqWrap6
    ld [wFqCX], a
    ld a, [wFqCY]
    bit 7, b
    jr z, .mu
    inc a
.mu:
    bit 6, b
    jr z, .my
    dec a
.my:
    call FqWrap6
    ld [wFqCY], a
    ld hl, SfxMove
    call SfxPlay
    jp FqCursor
.ab:
    ld a, [wJoyPressed]
    bit 0, a
    jp nz, FqSet
    bit 1, a
    jp nz, FqNoteKey
    jp FqCursor

; A (-1..6) wrapped into 0-5.
FqWrap6:
    bit 7, a
    jr z, .hi
    ld a, 5
    ret
.hi:
    cp 6
    ret c
    xor a
    ret

; HL = wFqSol + cursor, DE = the cursor index.
FqSolAtCursor:
    call FqCurIndex
    ld e, a
    ld d, 0
    ld hl, wFqSol
    add hl, de
    ret

; A: set the pen channel in the cell (or clear it if it holds the pen).
FqSet:
    call FqSolAtCursor
    bit 7, [hl]
    jr z, .free
    ld hl, SfxNope
    call SfxPlay
    jp FqCursor
.free:
    ld hl, wFqCell
    add hl, de
    ld a, [wFqPen]
    cp [hl]
    jr nz, .put
    xor a
    ld [hl], a
    ld hl, SfxErase
    call SfxPlay
    jr .after
.put:
    ld [hl], a
    ld hl, wFqNote
    add hl, de
    xor a
    ld [hl], a
    ; the pen channel leaves the peers' notes
    ld a, [wFqPen]
    dec a
    ld b, 1
.bit:
    and a
    jr z, .mask
    sla b
    dec a
    jr .bit
.mask:
    ld a, b
    cpl
    ld b, a
    ld h, d
    ld l, e
    add hl, hl
    add hl, hl
    ld d, h
    ld e, l
    add hl, hl
    add hl, de                  ; * 12
    ld de, FqPeers
    add hl, de
    ld c, 12
.peer:
    push hl
    ld a, [hl]
    ld hl, wFqNote
    add a, l
    ld l, a
    jr nc, .h
    inc h
.h:
    ld a, [hl]
    and b
    ld [hl], a
    pop hl
    inc hl
    dec c
    jr nz, .peer
    ld hl, SfxFill
    call SfxPlay
.after:
    call FqCheck
    push af
    call FqDrawAll
    pop af
    jp z, FqSolved
    jp FqCursor

; B: note the pen channel in an empty cell (again takes it off).
FqNoteKey:
    call FqSolAtCursor
    ld hl, wFqCell
    add hl, de
    ld a, [hl]
    and a
    jr z, .ok
    ld hl, SfxNope
    call SfxPlay
    jp FqCursor
.ok:
    ld hl, wFqNote
    add hl, de
    ld a, [wFqPen]
    dec a
    ld b, 1
.bit:
    and a
    jr z, .t
    sla b
    dec a
    jr .bit
.t:
    ld a, [hl]
    xor b
    ld [hl], a
    ld a, e
    call FqDrawCell
    ld hl, SfxCross
    call SfxPlay
    jp FqCursor

; ---------------------------------------------------------------- solved
FqSolved:
    ld a, 1
    ld [wFqDone], a
    ld a, $FF
    ld [wFqResPuz], a
    ld a, [wFqPuz]
    call FqSolvedBit
    ld a, [hl]
    or b
    ld [hl], a
    ld a, [wFqPuz]
    call FqBestPtr
    ld de, wFqSecs
    push hl
    call BetterTime
    pop hl
    jr nc, .nb
    ld a, [wFqSecs]
    ld [hl+], a
    ld a, [wFqSecs + 1]
    ld [hl], a
    ld a, 1
    ld [wFqNewBest], a
.nb:
    call SaveGame
    ld hl, SfxSolved
    call SfxPlay
    xor a
    ld bc, 0 * 256 + 16
    ld de, TxtFqDone1
    call FqText
    ld bc, 0 * 256 + 17
    ld de, TxtFqDone2
    call FqText
    ld a, [wFqSecs]
    ld l, a
    ld a, [wFqSecs + 1]
    ld h, a
    ld a, $08 | 1
    ld [wTextAttr], a
    ld bc, 11 * 256 + 16
    call PutTime
    ld a, [wFqNewBest]
    and a
    jp z, FqCursor
    ld a, 1
    ld bc, 15 * 256 + 17
    ld de, TxtFqNewBest
    call FqText
    jp FqCursor

FqDoneUpdate:
    call ShiftDoneKeys
    ret nz
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wFqSel]
    inc a
    ld hl, wFqCount
    cp [hl]
    jr nc, .list
    ld [wFqSel], a
    ld a, [wFqPuz]
    inc a
    ld [wFqPuz], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxOpen
    jp SfxPlay
.b:
    ld a, [wJoyPressed]
    and PAD_B
    ret z
.list:
    xor a
    ld [wFqMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

; ---------------------------------------------------------------- pause
FqPauseOpen:
    ld a, 1
    ld [wFqPause], a
    ld a, 1
    ld bc, 0 * 256 + 16
    ld de, TxtFqPause1
    call FqText
    xor a
    ld bc, 0 * 256 + 17
    ld de, TxtFqPause2
    call FqText
    ld hl, SfxPause
    call SfxPlay
    jp FqCursor

FqPauseUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .sel
    xor a
    ld [wFqPause], a
    call FqHelp
    jp FqCursor
.sel:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .b
    call FqReset
    call FqCheck
    call FqDrawAll
    call FqDrawTime
    xor a
    ld [wFqPause], a
    call FqHelp
    ld hl, SfxErase
    call SfxPlay
    jp FqCursor
.b:
    and PAD_B
    ret z
    xor a                       ; quit: the grid stays for next time
    ld [wFqMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay
