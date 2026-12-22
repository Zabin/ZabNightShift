; uplink.asm - Uplink: turn cable tiles until every terminal links to the dish.
;
; Setup (wUlMode 0): pick a size. Board (wUlMode 1): d-pad moves, A turns the
; tile clockwise, B back, Start pauses. Linked tiles light up; the network is
; up when every tile is linked and no cable ends in the air.
;
; Masks: bit 0 north, 1 east, 2 south, 3 west.

    jp UlEnter
    jp UlUpdate
    jp UlStatus

DEF UL_SCORE EQU wScores + 8    ; networks (2 bytes), best time per size (2 each)

SECTION "Uplink RAM", WRAM0[$D000]
wUlMask:: ds 72
wUlLit:: ds 72
wUlIn:: ds 72
wUlQ:: ds 80
wUlMode:: ds 1
wUlSize:: ds 1
wUlW:: ds 1
wUlH:: ds 1
wUlOX:: ds 1
wUlOY:: ds 1
wUlN:: ds 1
wUlSrc:: ds 1
wUlCX:: ds 1
wUlCY:: ds 1
wUlDone:: ds 1
wUlPause:: ds 1
wUlFrames:: ds 1
wUlSecs:: ds 2
wUlMoves:: ds 2
wUlNewBest:: ds 1
wUlLitN:: ds 1
wUlLoose:: ds 1
wUlCap:: ds 1
wUlFail:: ds 2
wUlCount:: ds 1
wUlT:: ds 6
wUlBuf:: ds 24

SECTION "Uplink code", ROMX, BANK[UPLINK_BANK]

UlStatus:
    ld hl, wStatusBuf
    ld de, TxtUlNets
.c:
    ld a, [de]
    and a
    jr z, .n
    ld [hl+], a
    inc de
    jr .c
.n:
    ld a, [UL_SCORE + 1]
    and a
    ld a, 99
    jr nz, .p
    ld a, [UL_SCORE]
    cp 100
    jr c, .p
    ld a, 99
.p:
    call DecText
    xor a
    ld [hl], a
    ret

UlEnter:
    ld hl, $8000
    ld de, UlTiles
    ld bc, UlTilesEnd - UlTiles
    call LoadTiles
    ld de, UlPals
    xor a
    ld b, 8
    call SetPals
    ld de, UlObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, [wUlMode]
    and a
    jp nz, UlBoardEnter
    jp UlSetupEnter

UlUpdate:
    ld a, [wUlMode]
    and a
    jp z, UlSetupUpdate
    jp UlBoardUpdate

; ---------------------------------------------------------------- setup
UlSetupEnter:
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 1 * 256 + 1
    ld de, TxtUlTitle
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 14 * 256 + 3
    ld de, TxtUlBest
    call PutText
    ld bc, 1 * 256 + 12
    ld de, TxtUlHelp1
    call PutText
    ld bc, 0 * 256 + 13
    ld de, TxtUlHelp2
    call PutText
    ld bc, 0 * 256 + 14
    ld de, TxtUlHelp3
    call PutText
    ld bc, 1 * 256 + 15
    ld de, TxtUlHelp4
    call PutText
    ld bc, 1 * 256 + 17
    ld de, TxtUlSel
    call PutText
    xor a
.each:
    push af
    call UlSetupLine
    pop af
    inc a
    cp UL_SIZES
    jr c, .each
    ret

UlSizeRow:
    ld l, a
    add a, a
    add a, a
    add a, l
    add a, l                    ; * 6
    ld l, a
    ld h, 0
    ld de, UlSizes
    add hl, de
    ret

UlBestPtr:
    add a, a
    ld l, a
    ld h, 0
    ld de, UL_SCORE + 2
    add hl, de
    ret

UlSetupLine:
    ld [wUlT], a
    ld b, a
    add a, a
    add a, b
    add a, 4
    ld c, a
    ld [wUlT + 1], a
    ld a, [wUlSize]
    cp b
    ld a, $08 | 0
    jr nz, .a
    ld a, $08 | 7
.a:
    ld [wTextAttr], a
    ld a, [wUlT]
    call UlSizeRow
    ld de, 4
    add hl, de
    ld a, [hl+]
    ld e, a
    ld d, [hl]
    ld b, 2
    ld a, [wUlT + 1]
    ld c, a
    call PutText
    ld a, [wUlT]
    ld b, a
    ld a, [wUlSize]
    cp b
    ld a, "@" - 32
    jr z, .p
    xor a
.p:
    push af
    ld a, [wUlT + 1]
    ld c, a
    pop af
    ld b, 0
    ld e, $08 | 7
    call PutTile
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [wUlT + 1]
    ld c, a
    ld b, 14
    ld a, [wUlT]
    call UlBestPtr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    or h
    jr nz, .t
    ld de, TxtUlNone
    jp PutText
.t:
    jp PutTime

UlSetupUpdate:
    ld a, [wJoyRep]
    and PAD_UP | PAD_DOWN
    jr z, .keys
    ld b, a
    ld a, [wUlSize]
    ld [wUlT + 2], a
    bit 6, b
    jr z, .dn
    and a
    jr nz, .u
    ld a, UL_SIZES
.u:
    dec a
    jr .set
.dn:
    inc a
    cp UL_SIZES
    jr c, .set
    xor a
.set:
    ld [wUlSize], a
    ld a, [wUlT + 2]
    call UlSetupLine
    ld a, [wUlSize]
    call UlSetupLine
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, 1
    ld [wUlMode], a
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
UlBoardEnter:
    ld a, [wUlSize]
    call UlSizeRow
    ld a, [hl+]
    ld [wUlW], a
    ld a, [hl+]
    ld [wUlH], a
    ld a, [hl+]
    ld [wUlOX], a
    ld a, [hl]
    ld [wUlOY], a
    call UlNew
    jp UlCursor

; A new network: a random tree from the dish, then every tile turned at random.
UlNew:
    ld a, [wUlW]
    ld l, a
    ld h, 0
    ld a, [wUlH]
    call MulHL
    ld a, l
    ld [wUlN], a
    ; the dish in the middle
    ld a, [wUlH]
    srl a
    ld l, a
    ld h, 0
    ld a, [wUlW]
    call MulHL
    ld a, [wUlW]
    srl a
    add a, l
    ld [wUlSrc], a
    xor a
    ld [wUlDone], a
    ld [wUlPause], a
    ld [wUlFrames], a
    ld [wUlSecs], a
    ld [wUlSecs + 1], a
    ld [wUlMoves], a
    ld [wUlMoves + 1], a
    ld [wUlNewBest], a
    ld a, [wUlW]
    srl a
    ld [wUlCX], a
    ld a, [wUlH]
    srl a
    ld [wUlCY], a
.again:
    call UlTree
    call UlScramble
    call UlLight
    ld a, [wUlDone]
    and a
    jr nz, .again
    call UlDrawAll
    jp UlBar

UlTree:
    ld hl, wUlMask
    ld bc, 72 * 2 + 72
    xor a
    call MemFill                ; masks, lit, in-tree
    ld a, 3
    ld [wUlCap], a
    xor a
    ld [wUlFail], a
    ld [wUlFail + 1], a
    ld a, [wUlSrc]
    ld e, a
    ld d, 0
    ld hl, wUlIn
    add hl, de
    ld [hl], 1
    ld a, 1
    ld [wUlCount], a
.grow:
    ld a, [wUlN]
    ld b, a
    ld a, [wUlCount]
    cp b
    ret z
    ; after many misses allow four-way tiles
    ld hl, wUlFail
    inc [hl]
    jr nz, .try
    inc hl
    inc [hl]
    ld a, [hl]
    cp 8
    jr c, .try
    ld a, 4
    ld [wUlCap], a
.try:
    ld a, [wUlN]
    ld e, a
    call RandBelow
    ld [wUlT], a                ; i
    ld e, a
    ld d, 0
    ld hl, wUlIn
    add hl, de
    ld a, [hl]
    and a
    jr z, .grow
    call Rand
    and 3
    ld b, a
    ld a, 1
    inc b
.sh:
    dec b
    jr z, .bit
    add a, a
    jr .sh
.bit:
    ld [wUlT + 1], a            ; the direction bit
    ld a, [wUlT]
    ld e, a
    ld d, 0
    ld hl, wUlMask
    add hl, de
    ld a, [wUlT + 1]
    and [hl]
    jr nz, .grow
    ld a, [hl]
    push hl
    ld e, a
    ld d, 0
    ld hl, UlBits
    add hl, de
    ld a, [wUlCap]
    ld e, a
    ld a, [hl]
    pop hl
    cp e
    jr nc, .grow
    ld a, [wUlT]
    ld c, a
    ld a, [wUlT + 1]
    call UlNeighbour            ; A = j or $FF
    cp $FF
    jr z, .grow
    ld [wUlT + 2], a
    ld e, a
    ld d, 0
    ld hl, wUlIn
    add hl, de
    ld a, [hl]
    and a
    jr nz, .grow
    ld [hl], 1
    ; join them
    ld a, [wUlT]
    ld e, a
    ld d, 0
    ld hl, wUlMask
    add hl, de
    ld a, [wUlT + 1]
    or [hl]
    ld [hl], a
    ld a, [wUlT + 2]
    ld e, a
    ld hl, wUlMask
    add hl, de
    ld a, [wUlT + 1]
    call UlOpp
    or [hl]
    ld [hl], a
    ld hl, wUlCount
    inc [hl]
    jp .grow

; A = the opposite of direction bit A. Keeps BC.
UlOpp:
    push bc
    ld b, a
    add a, a
    add a, a
    srl b
    srl b
    or b
    and $0F
    pop bc
    ret

; A = the cell next to cell C in direction bit A, or $FF off the board.
UlNeighbour:
    ld [wUlT + 3], a
    ; x = C mod W, y = C div W
    ld a, [wUlW]
    ld e, a
    ld a, c
    ld b, 0
.div:
    cp e
    jr c, .xy
    sub e
    inc b
    jr .div
.xy:                            ; A = x, B = y
    ld d, a
    ld a, [wUlT + 3]
    cp 1
    jr nz, .e
    ld a, b
    and a
    jr z, .off
    ld a, c
    sub e
    ret
.e:
    cp 2
    jr nz, .s
    ld a, d
    inc a
    cp e
    jr nc, .off
    ld a, c
    inc a
    ret
.s:
    cp 4
    jr nz, .w
    ld a, [wUlH]
    dec a
    cp b
    jr z, .off
    ld a, c
    add a, e
    ret
.w:
    ld a, d
    and a
    jr z, .off
    ld a, c
    dec a
    ret
.off:
    ld a, $FF
    ret

UlScramble:
    ld hl, wUlMask
    ld a, [wUlN]
    ld b, a
.l:
    call Rand
    and 3
    jr z, .n
    ld c, a
.r:
    push hl
    ld e, [hl]
    ld d, 0
    ld hl, UlRotCW
    add hl, de
    ld a, [hl]
    pop hl
    ld [hl], a
    dec c
    jr nz, .r
.n:
    inc hl
    dec b
    jr nz, .l
    ret

; Light every tile joined to the dish; wUlDone = 1 if all are and no cable
; ends in the air.
UlLight:
    ld hl, wUlLit
    ld bc, 72
    xor a
    call MemFill
    ld a, [wUlSrc]
    ld [wUlQ], a
    ld e, a
    ld d, 0
    ld hl, wUlLit
    add hl, de
    ld [hl], 1
    ld a, 1
    ld [wUlLitN], a
    ld [wUlT + 4], a            ; queue end
    xor a
    ld [wUlT + 5], a            ; queue start
.q:
    ld a, [wUlT + 5]
    ld b, a
    ld a, [wUlT + 4]
    cp b
    jr z, .loose
    ld e, b
    ld d, 0
    ld hl, wUlQ
    add hl, de
    ld c, [hl]                  ; cell i
    inc b
    ld a, b
    ld [wUlT + 5], a
    ld a, 1
.dir:
    ld [wUlT + 2], a
    call UlMaskOf               ; A = mask of C
    ld b, a
    ld a, [wUlT + 2]
    and b
    jr z, .nd
    push bc
    ld a, [wUlT + 2]
    call UlNeighbour
    pop bc
    cp $FF
    jr z, .nd
    ld [wUlT + 3], a            ; j
    push bc
    ld c, a
    call UlMaskOf
    ld b, a
    ld a, [wUlT + 2]
    call UlOpp
    and b
    pop bc
    jr z, .nd
    ld a, [wUlT + 3]
    ld e, a
    ld d, 0
    ld hl, wUlLit
    add hl, de
    ld a, [hl]
    and a
    jr nz, .nd
    ld [hl], 1
    ld hl, wUlLitN
    inc [hl]
    ld a, [wUlT + 4]
    ld e, a
    ld d, 0
    ld hl, wUlQ
    add hl, de
    ld a, [wUlT + 3]
    ld [hl], a
    ld a, [wUlT + 4]
    inc a
    ld [wUlT + 4], a
.nd:
    ld a, [wUlT + 2]
    add a, a
    cp 16
    jr c, .dir
    jr .q
.loose:
    xor a
    ld [wUlDone], a
    ld a, [wUlN]
    ld b, a
    ld a, [wUlLitN]
    cp b
    ret nz
    ; every cable meets one coming back
    ld c, 0
.cell:
    ld a, 1
.cdir:
    ld [wUlT + 2], a
    call UlMaskOf
    ld b, a
    ld a, [wUlT + 2]
    and b
    jr z, .cn
    push bc
    ld a, [wUlT + 2]
    call UlNeighbour
    pop bc
    cp $FF
    ret z
    push bc
    ld c, a
    call UlMaskOf
    ld b, a
    ld a, [wUlT + 2]
    call UlOpp
    and b
    pop bc
    ret z
.cn:
    ld a, [wUlT + 2]
    add a, a
    cp 16
    jr c, .cdir
    inc c
    ld a, [wUlN]
    cp c
    jr nz, .cell
    ld a, 1
    ld [wUlDone], a
    ret

; A = the mask of cell C. Keeps BC.
UlMaskOf:
    push hl
    ld e, c
    ld d, 0
    ld hl, wUlMask
    add hl, de
    ld a, [hl]
    pop hl
    ret

UlDrawAll:
    ld c, 0
.l:
    call UlDrawCell
    inc c
    ld a, [wUlN]
    cp c
    jr nz, .l
    ret

; Draw cell C (2x2 tiles). Keeps C.
UlDrawCell:
    push bc
    call UlMaskOf
    add a, a
    add a, a
    add a, UL_T_CELL
    ld d, a
    ld a, [wUlSrc]
    cp c
    jr nz, .ns
    ld a, d
    add a, 64
    ld d, a
.ns:
    ld e, 1
    push de
    ld e, c
    ld d, 0
    ld hl, wUlLit
    add hl, de
    pop de
    ld a, [hl]
    and a
    jr z, .p
    inc e
    ld a, [wUlDone]
    and a
    jr z, .p
    inc e
.p:
    ; x, y
    ld a, [wUlW]
    ld b, a
    ld a, c
    ld c, 0
.div:
    cp b
    jr c, .xy
    sub b
    inc c
    jr .div
.xy:
    add a, a
    ld b, a
    ld a, [wUlOX]
    add a, b
    ld b, a
    ld a, c
    add a, a
    ld c, a
    ld a, [wUlOY]
    add a, c
    ld c, a
    ld a, d
    push bc
    push de
    call PutTile
    pop de
    pop bc
    inc b
    inc d
    ld a, d
    push bc
    push de
    call PutTile
    pop de
    pop bc
    dec b
    inc c
    inc d
    ld a, d
    push bc
    push de
    call PutTile
    pop de
    pop bc
    inc b
    inc d
    ld a, d
    call PutTile
    pop bc
    ret

UlBar:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtUlBlank
    call PutText
    ld bc, 0 * 256 + 1
    ld de, TxtUlBlank
    call PutText
    ld bc, 1 * 256 + 0
    ld de, TxtUlLinked
    call PutText
    ld bc, 10 * 256 + 0
    ld de, TxtUlTime
    call PutText
    ld bc, 1 * 256 + 1
    ld de, TxtUlMoves
    call PutText
    call UlShowLinked
    call UlShowMoves
    jp UlShowTime

UlShowLinked:
    ld a, $08 | 7
    ld [wTextAttr], a
    ld hl, wUlBuf
    ld a, [wUlLitN]
    call DecText
    ld a, "/"
    ld [hl+], a
    ld a, [wUlN]
    call DecText
    ld a, " "
    ld [hl+], a
    xor a
    ld [hl], a
    ld bc, 8 * 256 + 0
    ld de, wUlBuf
    jp PutText

UlShowMoves:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [wUlMoves + 1]
    and a
    ld a, 255
    jr nz, .p
    ld a, [wUlMoves]
.p:
    ld hl, wUlBuf
    call NumText3
    ld bc, 7 * 256 + 1
    ld de, wUlBuf
    jp PutText

UlShowTime:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [wUlSecs]
    ld l, a
    ld a, [wUlSecs + 1]
    ld h, a
    ld bc, 15 * 256 + 0
    jp PutTime

UlCursor:
    ld a, [wUlDone]
    and a
    jr z, .show
    ld hl, ShadowOAM
    jp HideFrom
.show:
    ld a, [wUlCY]
    add a, a
    ld b, a
    ld a, [wUlOY]
    add a, b
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [wUlCX]
    add a, a
    ld c, a
    ld a, [wUlOX]
    add a, c
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, 10
    ld d, UL_T_CUR
    jp Corners

UlBoardUpdate:
    ld a, [wUlDone]
    and a
    jp nz, UlDoneUpdate
    ld a, [wUlPause]
    and a
    jp nz, UlPauseUpdate
    ld hl, wUlFrames
    inc [hl]
    ld a, [hl]
    cp 60
    jr c, .keys
    ld [hl], 0
    ld hl, wUlSecs
    call SecsTick
    call UlShowTime
.keys:
    ld a, [wJoyPressed]
    bit 3, a
    jp nz, UlPauseOpen
    and PAD_A | PAD_B
    jr z, .move
    ; turn the tile
    ld b, a
    ld a, [wUlCY]
    ld l, a
    ld h, 0
    ld a, [wUlW]
    call MulHL
    ld a, [wUlCX]
    add a, l
    ld c, a
    ld e, a
    ld d, 0
    ld hl, wUlMask
    add hl, de
    push hl
    ld e, [hl]
    ld hl, UlRotCW
    bit 0, b
    jr nz, .cw
    ld hl, UlRotCCW
.cw:
    add hl, de
    ld a, [hl]
    pop hl
    ld [hl], a
    ld hl, wUlMoves
    inc [hl]
    jr nz, .m
    inc hl
    inc [hl]
.m:
    call UlLight
    call UlDrawAll
    call UlShowLinked
    call UlShowMoves
    ld a, [wUlDone]
    and a
    jp nz, UlWin
    ld hl, SfxCross
    call SfxPlay
.move:
    ld a, [wJoyRep]
    and $F0
    jp z, UlCursor
    ld b, a
    ld a, [wUlCX]
    bit 4, b
    jr z, .l
    inc a
    ld hl, wUlW
    cp [hl]
    jr c, .l
    xor a
.l:
    bit 5, b
    jr z, .x
    and a
    jr nz, .l1
    ld a, [wUlW]
.l1:
    dec a
.x:
    ld [wUlCX], a
    ld a, [wUlCY]
    bit 7, b
    jr z, .u
    inc a
    ld hl, wUlH
    cp [hl]
    jr c, .u
    xor a
.u:
    bit 6, b
    jr z, .y
    and a
    jr nz, .u1
    ld a, [wUlH]
.u1:
    dec a
.y:
    ld [wUlCY], a
    ld a, $42
    call SfxDrum
    jp UlCursor

UlWin:
    call UlDrawAll
    ld hl, SfxSolved
    call SfxPlay
    ld hl, UL_SCORE
    inc [hl]
    jr nz, .b
    inc hl
    inc [hl]
.b:
    ld a, [wUlSize]
    call UlBestPtr
    ld de, wUlSecs
    push hl
    call BetterTime
    pop hl
    jr nc, .save
    ld a, [wUlSecs]
    ld [hl+], a
    ld a, [wUlSecs + 1]
    ld [hl], a
    ld a, 1
    ld [wUlNewBest], a
.save:
    call SaveGame
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtUlWon1
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 1
    ld de, TxtUlWon2
    call PutText
    ld a, [wUlNewBest]
    and a
    jp z, UlCursor
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 15 * 256 + 1
    ld de, TxtUlNewBest
    call PutText
    jp UlCursor

UlDoneUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    call UlNew
    jp UlCursor
.b:
    ld a, [wJoyPressed]
    and PAD_B
    ret z
UlToSetup:
    xor a
    ld [wUlMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

UlPauseOpen:
    ld a, 1
    ld [wUlPause], a
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtUlPause1
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 1
    ld de, TxtUlPause2
    call PutText
    ld hl, SfxPause
    jp SfxPlay

UlPauseUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .sel
    xor a
    ld [wUlPause], a
    call UlBar
    ld hl, SfxPause
    jp SfxPlay
.sel:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .b
    call UlNew
    jp UlCursor
.b:
    bit 1, a
    ret z
    jp UlToSetup
