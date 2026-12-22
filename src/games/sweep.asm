; sweep.asm - Debris Sweep: clear a sector without touching the debris.
;
; Setup screen (wDsMode 0): pick a size. Field (wDsMode 1): A reveals (on a
; number with enough flags round it, clears the rest of its neighbours), B
; flags, Start pauses. The debris is placed after the first reveal, never
; next to it.
;
; Cell byte: bits 0-3 debris neighbours, bit 4 debris, bit 5 open, bit 6 flag.

    jp DsEnter
    jp DsUpdate
    jp DsStatus

DEF DS_DEBRIS EQU 4
DEF DS_OPEN   EQU 5
DEF DS_FLAG   EQU 6
DEF DS_SCORE  EQU wScores + 0   ; clears (2 bytes), then best time per size (2 each)

SECTION "Sweep RAM", WRAM0[$D000]
wDsCell:: ds 320
wDsQ:: ds 660                   ; cells waiting to open (2 bytes each)
wDsMode:: ds 1
wDsSize:: ds 1
wDsW:: ds 1
wDsH:: ds 1
wDsMines:: ds 1
wDsOX:: ds 1
wDsOY:: ds 1
wDsFlags:: ds 1
wDsLeft:: ds 2                  ; safe cells still closed
wDsCX:: ds 1
wDsCY:: ds 1
wDsPlaced:: ds 1                ; debris placed yet
wDsEnd:: ds 1                   ; 0 playing, 1 won, 2 lost
wDsPause:: ds 1
wDsFrames:: ds 1
wDsSecs:: ds 2
wDsQN:: ds 2
wDsBuf:: ds 24
wDsNewBest:: ds 1
wDsT:: ds 4
wDsRows:: ds 32                ; address of each row's first cell

SECTION "Sweep code", ROMX, BANK[SWEEP_BANK]

DsStatus:
    ld hl, wStatusBuf
    ld de, TxtDsClears
.c:
    ld a, [de]
    and a
    jr z, .n
    ld [hl+], a
    inc de
    jr .c
.n:
    ld a, [DS_SCORE + 1]
    and a
    ld a, 99
    jr nz, .big
    ld a, [DS_SCORE]
    cp 100
    jr c, .ok
    ld a, 99
.big:
.ok:
    call DecText
    xor a
    ld [hl], a
    ret

DsEnter:
    ld hl, $8000
    ld de, DsTiles
    ld bc, DsTilesEnd - DsTiles
    call LoadTiles
    ld de, DsPals
    xor a
    ld b, 8
    call SetPals
    ld de, DsObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, [wDsMode]
    and a
    jp nz, DsFieldEnter
    jp DsSetupEnter

DsUpdate:
    ld a, [wDsMode]
    and a
    jp z, DsSetupUpdate
    jp DsFieldUpdate

; ---------------------------------------------------------------- setup
DsSetupEnter:
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 1 * 256 + 1
    ld de, TxtDsTitle
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 14 * 256 + 3
    ld de, TxtDsBest
    call PutText
    ld bc, 1 * 256 + 13
    ld de, TxtDsHelp1
    call PutText
    ld bc, 0 * 256 + 14
    ld de, TxtDsHelp2
    call PutText
    ld bc, 0 * 256 + 15
    ld de, TxtDsHelp3
    call PutText
    ld bc, 1 * 256 + 17
    ld de, TxtDsSel
    call PutText
    xor a
.each:
    push af
    call DsSetupLine
    pop af
    inc a
    cp DS_SIZES
    jr c, .each
    ret

; Size A's line: name, debris count, best time (amber when chosen).
DsSetupLine:
    ld [wDsT], a
    ld b, a
    add a, a
    add a, b
    add a, 4                    ; rows 4, 7, 10
    ld c, a
    ld [wDsT + 1], a
    ld a, [wDsSize]
    cp b
    ld a, $08 | 0
    jr nz, .a
    ld a, $08 | 7
.a:
    ld [wTextAttr], a
    ld a, [wDsT]
    call DsSizeRow              ; HL = its DsSizes row
    ld de, 5
    add hl, de
    ld a, [hl+]
    ld e, a
    ld d, [hl]
    ld b, 2
    ld a, [wDsT + 1]
    ld c, a
    call PutText
    ; pointer
    ld a, [wDsT]
    ld b, a
    ld a, [wDsSize]
    cp b
    ld a, "@" - 32
    jr z, .p
    xor a
.p:
    ld b, 0
    ld e, $08 | 7
    push af
    ld a, [wDsT + 1]
    ld c, a
    pop af
    call PutTile
    ; debris count and best
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [wDsT]
    call DsSizeRow
    inc hl
    inc hl
    ld a, [hl]
    ld hl, wDsBuf
    call DecText
    ld a, " "
    ld [hl+], a
    ld de, TxtDsDebris
.cp:
    ld a, [de]
    ld [hl+], a
    inc de
    and a
    jr nz, .cp
    ld a, [wDsT + 1]
    inc a
    ld c, a
    ld b, 4
    ld de, wDsBuf
    call PutText
    ld b, 14
    call DsBestPtr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    or h
    jr nz, .time
    ld de, TxtDsNone
    jp PutText
.time:
    jp PutTime

; HL = the DsSizes row of size A.
DsSizeRow:
    ld l, a
    add a, a
    add a, a
    add a, a
    sub l                       ; * 7
    ld l, a
    ld h, 0
    ld de, DsSizes
    add hl, de
    ret

; HL = the best time of size wDsT.
DsBestPtr:
    ld a, [wDsT]
    add a, a
    ld l, a
    ld h, 0
    ld de, DS_SCORE + 2
    add hl, de
    ret

DsSetupUpdate:
    ld a, [wJoyRep]
    and PAD_UP | PAD_DOWN
    jr z, .keys
    ld b, a
    ld a, [wDsSize]
    ld [wDsT + 2], a
    bit 6, b
    jr z, .dn
    and a
    jr nz, .u
    ld a, DS_SIZES
.u:
    dec a
    jr .set
.dn:
    inc a
    cp DS_SIZES
    jr c, .set
    xor a
.set:
    ld [wDsSize], a
    ld a, [wDsT + 2]
    call DsSetupLine
    ld a, [wDsSize]
    call DsSetupLine
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, 1
    ld [wDsMode], a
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

; ---------------------------------------------------------------- the field
DsFieldEnter:
    ld a, [wDsSize]
    call DsSizeRow
    ld a, [hl+]
    ld [wDsW], a
    ld a, [hl+]
    ld [wDsH], a
    ld a, [hl+]
    ld [wDsMines], a
    ld a, [hl+]
    ld [wDsOX], a
    ld a, [hl]
    ld [wDsOY], a
    call DsNewField
    jp DsCursor

; A fresh field: every cell closed, no debris yet.
DsNewField:
    call DsRowTable
    ld hl, wDsCell
    ld bc, 320
    xor a
    call MemFill
    xor a
    ld [wDsFlags], a
    ld [wDsPlaced], a
    ld [wDsEnd], a
    ld [wDsPause], a
    ld [wDsFrames], a
    ld [wDsSecs], a
    ld [wDsSecs + 1], a
    ld [wDsNewBest], a
    ld a, [wDsW]
    srl a
    ld [wDsCX], a
    ld a, [wDsH]
    srl a
    ld [wDsCY], a
    ; safe cells = W * H - mines
    ld a, [wDsW]
    ld l, a
    ld h, 0
    ld a, [wDsH]
    call MulHL
    ld a, [wDsMines]
    ld e, a
    ld d, 0
    ld a, l
    sub e
    ld l, a
    ld a, h
    sbc a, d
    ld h, a
    ld a, l
    ld [wDsLeft], a
    ld a, h
    ld [wDsLeft + 1], a
    call DsDrawAll
    jp DsStatusBar

DsDrawAll:
    ld c, 0
.y:
    ld b, 0
.x:
    call DsDrawCell
    inc b
    ld a, [wDsW]
    cp b
    jr nz, .x
    inc c
    ld a, [wDsH]
    cp c
    jr nz, .y
    ret

; HL = the cell B, C. Keeps BC and DE.
DsPtr:
    push de
    ld a, c
    add a, a
    ld e, a
    ld d, 0
    ld hl, wDsRows
    add hl, de
    ld a, [hl+]
    ld h, [hl]
    add a, b
    ld l, a
    jr nc, .nc
    inc h
.nc:
    pop de
    ret

; The row table for the field's width.
DsRowTable:
    ld hl, wDsRows
    ld de, wDsCell
    ld a, [wDsW]
    ld c, a
    ld b, 16
.l:
    ld a, e
    ld [hl+], a
    ld a, d
    ld [hl+], a
    ld a, e
    add a, c
    ld e, a
    jr nc, .n
    inc d
.n:
    dec b
    jr nz, .l
    ret

; Draw cell B, C. Keeps BC.
DsDrawCell:
    call DsPtr
    ld a, [hl]
    ld d, a
    bit DS_OPEN, a
    jr nz, .open
    ld a, [wDsEnd]
    cp 2
    jr nz, .closed
    ; lost: show the debris, and flags that were wrong
    bit DS_DEBRIS, d
    jr z, .notd
    bit DS_FLAG, d
    jr nz, .closed
    ld a, DS_T_DEBRIS
    ld e, 1
    jr .put
.notd:
    bit DS_FLAG, d
    jr z, .closed
    ld a, DS_T_WRONG
    ld e, 1
    jr .put
.closed:
    ld a, DS_T_HIDDEN
    bit DS_FLAG, d
    jr z, .h
    ld a, DS_T_FLAG
.h:
    ld e, 1
    jr .put
.open:
    bit DS_DEBRIS, d
    jr z, .num
    ld a, DS_T_HIT
    ld e, 6
    jr .put
.num:
    ld a, d
    and $0F
    push hl
    ld e, a
    ld d, 0
    ld hl, DsNumPal
    add hl, de
    ld a, [hl]
    pop hl
    push af
    ld a, e
    add a, DS_T_OPEN
    ld d, a
    pop af
    ld e, a
    ld a, d
.put:
    push bc
    push af
    ld a, [wDsOX]
    add a, b
    ld b, a
    ld a, [wDsOY]
    add a, c
    ld c, a
    pop af
    call PutTile
    pop bc
    ret

; Rows 0-1: debris left and the time.
DsStatusBar:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtBlank20Ds
    call PutText
    ld bc, 0 * 256 + 1
    ld de, TxtBlank20Ds
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 1 * 256 + 0
    ld de, TxtDsDebris
    call PutText
    ld bc, 10 * 256 + 0
    ld de, TxtDsTime
    call PutText
    call DsShowLeft
    jp DsShowTime

DsShowLeft:
    ld a, $08 | 7
    ld [wTextAttr], a
    ld a, [wDsFlags]
    ld b, a
    ld a, [wDsMines]
    sub b
    jr nc, .p
    xor a
.p:
    call NumText3Here
    ld bc, 8 * 256 + 0
    ld de, wDsBuf
    jp PutText

; wDsBuf = A as 3 characters.
NumText3Here:
    ld hl, wDsBuf
    jp NumText3

DsShowTime:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [wDsSecs]
    ld l, a
    ld a, [wDsSecs + 1]
    ld h, a
    ld bc, 15 * 256 + 0
    jp PutTime

DsCursor:
    ld a, [wDsEnd]
    and a
    jr z, .show
    ld hl, ShadowOAM
    jp HideFrom
.show:
    ld a, [wDsOY]
    ld hl, wDsCY
    add a, [hl]
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [wDsOX]
    ld hl, wDsCX
    add a, [hl]
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, 2
    ld d, DS_T_CUR
    jp Corners

DsFieldUpdate:
    ld a, [wDsEnd]
    and a
    jp nz, DsEndUpdate
    ld a, [wDsPause]
    and a
    jp nz, DsPauseUpdate
    ld a, [wDsPlaced]           ; the clock starts with the first reveal
    and a
    jr z, .keys
    ld hl, wDsFrames
    inc [hl]
    ld a, [hl]
    cp 60
    jr c, .keys
    ld [hl], 0
    ld hl, wDsSecs
    call SecsTick
    call DsShowTime
.keys:
    ld a, [wJoyPressed]
    bit 3, a
    jp nz, DsPauseOpen
    bit 0, a
    jr z, .b
    call DsPress
    jr .move
.b:
    bit 1, a
    jr z, .move
    call DsFlag
.move:
    ld a, [wJoyRep]
    and $F0
    jp z, DsCursor
    ld b, a
    ld a, [wDsCX]
    bit 4, b
    jr z, .l
    inc a
    ld hl, wDsW
    cp [hl]
    jr c, .l
    xor a
.l:
    bit 5, b
    jr z, .x
    and a
    jr nz, .l1
    ld a, [wDsW]
.l1:
    dec a
.x:
    ld [wDsCX], a
    ld a, [wDsCY]
    bit 7, b
    jr z, .u
    inc a
    ld hl, wDsH
    cp [hl]
    jr c, .u
    xor a
.u:
    bit 6, b
    jr z, .y
    and a
    jr nz, .u1
    ld a, [wDsH]
.u1:
    dec a
.y:
    ld [wDsCY], a
    ld a, $42
    call SfxDrum
    jp DsCursor

DsCurBC:
    ld a, [wDsCX]
    ld b, a
    ld a, [wDsCY]
    ld c, a
    ret

; B: flag or unflag a closed cell.
DsFlag:
    call DsCurBC
    call DsPtr
    ld a, [hl]
    bit DS_OPEN, a
    ret nz
    xor 1 << DS_FLAG
    ld [hl], a
    bit DS_FLAG, a
    ld hl, wDsFlags
    jr z, .off
    inc [hl]
    jr .d
.off:
    dec [hl]
.d:
    call DsDrawCell
    call DsShowLeft
    ld hl, SfxCross
    jp SfxPlay

; A: reveal, or clear round a number.
DsPress:
    call DsCurBC
    call DsPtr
    ld a, [hl]
    bit DS_FLAG, a
    ret nz
    bit DS_OPEN, a
    jr nz, DsChord
    ld a, [wDsPlaced]
    and a
    call z, DsPlace
    call DsCurBC
    call DsReveal
    jp DsAfter

; On an open number with that many flags round it: open the other neighbours.
DsChord:
    and $0F
    ret z
    ld [wDsT + 3], a
    call DsCurBC
    ld e, 0                     ; flags round it
    call DsCountFlags
    ld a, [wDsT + 3]
    cp e
    ret nz
    call DsCurBC
    ld d, -1
.dy:
    ld e, -1
.dx:
    push de
    push bc
    ld a, b
    add a, e
    ld b, a
    ld a, c
    add a, d
    ld c, a
    call DsInside
    jr nc, .skip
    call DsPtr
    ld a, [hl]
    bit DS_FLAG, a
    jr nz, .skip
    bit DS_OPEN, a
    jr nz, .skip
    call DsReveal
.skip:
    pop bc
    pop de
    inc e
    ld a, e
    cp 2
    jr nz, .dx
    inc d
    ld a, d
    cp 2
    jr nz, .dy
    jp DsAfter

; E = flags round B, C.
DsCountFlags:
    ld d, -1
.dy:
    ld a, -1
.dx:
    push af
    push bc
    push de
    add a, b
    ld b, a
    ld a, c
    add a, d
    ld c, a
    call DsInside
    jr nc, .no
    call DsPtr
    bit DS_FLAG, [hl]
    jr z, .no
    pop de
    inc e
    push de
.no:
    pop de
    pop bc
    pop af
    inc a
    cp 2
    jr nz, .dx
    inc d
    ld a, d
    cp 2
    jr nz, .dy
    ret

; Carry set if B, C is inside the field (B and C may be -1).
DsInside:
    ld a, [wDsW]
    ld e, a
    ld a, b
    cp e
    ret nc
    ld a, [wDsH]
    ld e, a
    ld a, c
    cp e
    ret

; After a reveal: won, lost, or carry on.
DsAfter:
    ld a, [wDsEnd]
    cp 2
    jp z, DsLose
    ld a, [wDsLeft]
    ld b, a
    ld a, [wDsLeft + 1]
    or b
    jp z, DsWin
    ld hl, SfxFill
    jp SfxPlay

; Open B, C and, from cells with no debris round them, everything joined.
DsReveal:
    call DsPtr
    ld a, [hl]
    and (1 << DS_OPEN) | (1 << DS_FLAG)
    ret nz
    bit DS_DEBRIS, [hl]
    jr z, .safe
    set DS_OPEN, [hl]
    ld a, 2
    ld [wDsEnd], a
    jp DsDrawCell
.safe:
    xor a
    ld [wDsQN], a
    ld [wDsQN + 1], a
    call DsPush
.loop:
    ld a, [wDsQN]
    ld e, a
    ld a, [wDsQN + 1]
    or e
    ret z
    call DsPop                  ; B, C
    call DsPtr
    ld a, [hl]
    and (1 << DS_OPEN) | (1 << DS_FLAG) | (1 << DS_DEBRIS)
    jr nz, .loop
    set DS_OPEN, [hl]
    ld a, [hl]
    and $0F
    push af
    push hl
    ld hl, wDsLeft
    ld a, [hl]
    sub 1
    ld [hl+], a
    ld a, [hl]
    sbc a, 0
    ld [hl], a
    pop hl
    call DsDrawCell
    pop af
    jr nz, .loop
    ; no debris round it: its closed neighbours open too
    ld d, -1
.dy:
    ld e, -1
.dx:
    push de
    push bc
    ld a, b
    add a, e
    ld b, a
    ld a, c
    add a, d
    ld c, a
    call DsInside
    jr nc, .skip
    call DsPtr
    ld a, [hl]
    and (1 << DS_OPEN) | (1 << DS_FLAG) | $80
    jr nz, .skip
    call DsPush
.skip:
    pop bc
    pop de
    inc e
    ld a, e
    cp 2
    jr nz, .dx
    inc d
    ld a, d
    cp 2
    jr nz, .dy
    jr .loop

; Queue B, C (once: bit 7 marks it queued).
DsPush:
    call DsPtr
    set 7, [hl]
    ld a, [wDsQN]
    ld l, a
    ld a, [wDsQN + 1]
    ld h, a
    push hl
    add hl, hl
    ld de, wDsQ
    add hl, de
    ld [hl], b
    inc hl
    ld [hl], c
    pop hl
    inc hl
    ld a, h                     ; never past the queue (it can't fill: each
    cp 1                        ; cell joins it at most 9 times... keep 330)
    jr c, .ok
    ld a, l
    cp 330 - 256
    ret nc
.ok:
    ld a, l
    ld [wDsQN], a
    ld a, h
    ld [wDsQN + 1], a
    ret

DsPop:
    ld a, [wDsQN]
    ld l, a
    ld a, [wDsQN + 1]
    ld h, a
    dec hl
    ld a, l
    ld [wDsQN], a
    ld a, h
    ld [wDsQN + 1], a
    add hl, hl
    ld de, wDsQ
    add hl, de
    ld b, [hl]
    inc hl
    ld c, [hl]
    ret

; Place the debris, never on or next to the cursor, then count neighbours.
DsPlace:
    ld a, 1
    ld [wDsPlaced], a
    ld a, [wDsMines]
    ld [wDsT + 2], a
.next:
    ld a, [wDsW]
    ld e, a
    call RandBelow
    ld b, a
    ld a, [wDsH]
    ld e, a
    call RandBelow
    ld c, a
    ; not within one of the cursor
    ld a, [wDsCX]
    sub b
    jr nc, .ax
    cpl
    inc a
.ax:
    cp 2
    jr nc, .far
    ld a, [wDsCY]
    sub c
    jr nc, .ay
    cpl
    inc a
.ay:
    cp 2
    jr c, .next
.far:
    call DsPtr
    bit DS_DEBRIS, [hl]
    jr nz, .next
    set DS_DEBRIS, [hl]
    ; one more for each neighbour
    ld d, -1
.ny:
    ld e, -1
.nx:
    push bc
    push de
    ld a, b
    add a, e
    ld b, a
    ld a, c
    add a, d
    ld c, a
    call DsInside
    jr nc, .nn
    call DsPtr
    inc [hl]
.nn:
    pop de
    pop bc
    inc e
    ld a, e
    cp 2
    jr nz, .nx
    inc d
    ld a, d
    cp 2
    jr nz, .ny
    ld hl, wDsT + 2
    dec [hl]
    jp nz, .next
    ret

DsLose:
    call DsDrawAll
    ld hl, SfxNope
    call SfxPlay
    ld bc, 0 * 256 + 0
    ld de, TxtDsLost1
    jr DsEndBar

DsWin:
    ld a, 1
    ld [wDsEnd], a
    ld hl, SfxSolved
    call SfxPlay
    ; every debris cell gets its flag
    ld hl, wDsCell
    ld bc, 320
.f:
    bit DS_DEBRIS, [hl]
    jr z, .nf
    set DS_FLAG, [hl]
.nf:
    inc hl
    dec bc
    ld a, b
    or c
    jr nz, .f
    ld a, [wDsMines]
    ld [wDsFlags], a
    call DsDrawAll
    ; one more clear, and the best time
    ld hl, DS_SCORE
    inc [hl]
    jr nz, .b
    inc hl
    inc [hl]
.b:
    ld a, [wDsSize]
    ld [wDsT], a
    call DsBestPtr
    ld de, wDsSecs
    push hl
    call BetterTime
    pop hl
    jr nc, .save
    ld a, [wDsSecs]
    ld [hl+], a
    ld a, [wDsSecs + 1]
    ld [hl], a
    ld a, 1
    ld [wDsNewBest], a
.save:
    call SaveGame
    ld bc, 0 * 256 + 0
    ld de, TxtDsWon1
DsEndBar:
    ld a, $08 | 7
    ld [wTextAttr], a
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 1
    ld de, TxtDsEnd2
    call PutText
    ld a, [wDsEnd]
    cp 1
    jr nz, .t
    ld a, [wDsSecs]
    ld l, a
    ld a, [wDsSecs + 1]
    ld h, a
    ld bc, 14 * 256 + 0
    call PutTime
    ld a, [wDsNewBest]
    and a
    jr z, .t
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 15 * 256 + 1
    ld de, TxtDsNewBest
    call PutText
.t:
    jp DsCursor

DsEndUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    call DsNewField
    jp DsCursor
.b:
    ld a, [wJoyPressed]
    and PAD_B
    ret z
DsToSetup:
    xor a
    ld [wDsMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

DsPauseOpen:
    ld a, 1
    ld [wDsPause], a
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtDsPause1
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 1
    ld de, TxtDsPause2
    call PutText
    ld hl, SfxPause
    jp SfxPlay

DsPauseUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .sel
    xor a
    ld [wDsPause], a
    call DsStatusBar
    ld hl, SfxPause
    jp SfxPlay
.sel:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .b
    call DsNewField
    jp DsCursor
.b:
    bit 1, a
    ret z
    jp DsToSetup
