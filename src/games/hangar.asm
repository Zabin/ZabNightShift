; hangar.asm - Hangar: push every crate onto a loading pad.
;
; List (wHgMode 0): the pack's levels; Select the next pack, A opens, B menu.
; Level (wHgMode 1): the d-pad walks the loader, pushing a crate in its way
; if the cell beyond is free; B undoes the last move (all the way back);
; Start pauses (resume, reset, quit). Each level shows its par, the fewest
; pushes that clear it; the best pushes and moves are saved.

    jp HgEnter
    jp HgUpdate
    jp HgStatus

DEF HG_SCORE EQU wScores2 + 288 ; best pushes per level (30, 0 = not cleared), then best moves (30)
DEF HG_MOVES EQU HG_SCORE + 30
DEF HG_HIST  EQU 1024           ; moves kept for undo

SECTION "Hangar RAM", WRAM0[$D000]
wHgCell:: ds 80                 ; 0 floor, 1 wall, 2 pad, 3 outside; +4 a crate
wHgHist:: ds HG_HIST            ; each move: way (0 right 1 down 2 left 3 up) | $80 if it pushed
wHgHistN:: ds 2
wHgLevel:: ds 6                 ; width, height, par, crates, loader column, row
wHgInit:: ds 1
wHgMode:: ds 1
wHgPack:: ds 1
wHgSel:: ds 1
wHgPuz:: ds 1
wHgFirst:: ds 1
wHgCount:: ds 1
wHgName:: ds 2
wHgPX:: ds 1
wHgPY:: ds 1
wHgGX:: ds 1                    ; the map's top-left tile
wHgGY:: ds 1
wHgMoves:: ds 2
wHgPushes:: ds 2
wHgDone:: ds 1
wHgPause:: ds 1
wHgNewBest:: ds 1
wHgT:: ds 8
wHgBuf:: ds 24

SECTION "Hangar code", ROMX, BANK[HANGAR_BANK]

; ---------------------------------------------------------------- status
HgStatus:
    call HgClearedCount
    ld c, a
    ld hl, wStatusBuf
    ld de, TxtHgCleared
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
    ld de, TxtHgOf
.c2:
    ld a, [de]
    ld [hl+], a
    inc de
    and a
    jr nz, .c2
    ret

HgClearedCount:
    ld hl, HG_SCORE
    ld b, HG_LEVELS
    ld c, 0
.l:
    ld a, [hl+]
    and a
    jr z, .z
    inc c
.z:
    dec b
    jr nz, .l
    ld a, c
    ret

; ---------------------------------------------------------------- entering
HgEnter:
    ld hl, $8000
    ld de, HgTiles
    ld bc, HgTilesEnd - HgTiles
    call LoadTiles
    ld de, HgPals
    xor a
    ld b, 8
    call SetPals
    ld de, HgObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, [wHgInit]
    and a
    jr nz, .go
    inc a
    ld [wHgInit], a
    call ShiftPuz               ; a Full Shift: straight to its level
    jr nc, .go
    ld [wHgPuz], a
    ld [wHgSel], a
    ld a, 1
    ld [wHgMode], a
.go:
    call HgPackInfo
    ld a, [wHgMode]
    and a
    jp nz, HgLevelEnter
    jp HgListEnter

HgUpdate:
    ld a, [wHgMode]
    and a
    jp z, HgListUpdate
    jp HgLevelUpdate

HgPackInfo:
    ld a, [wHgPack]
    ld l, a
    add a, a
    add a, a
    add a, l
    ld e, a
    ld d, 0
    ld hl, HgPacks
    add hl, de
    ld a, [hl+]
    ld [wHgFirst], a
    ld a, [hl+]
    ld [wHgCount], a
    inc hl
    ld a, [hl+]
    ld [wHgName], a
    ld a, [hl]
    ld [wHgName + 1], a
    ret

; Text DE at column B, row C in palette A (A kept).
HgText:
    or $08
    ld [wTextAttr], a
    push af
    call PutText
    pop af
    ret

; HL = the record of level A.
HgRecord:
    ld l, a
    ld h, 0
    ld a, 96
    call MulHL
    ld de, HgData
    add hl, de
    ret

; ---------------------------------------------------------------- the list
HgListEnter:
    ld hl, ShadowOAM
    call HideFrom
    ld a, 7
    ld bc, 1 * 256 + 1
    ld de, TxtHgTitle
    call HgText
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtHgListFoot
    call HgText
    ld a, 6
    ld bc, 1 * 256 + 11
    ld de, TxtHgUndo
    call HgText
    jp HgListDraw

HgListDraw:
    ld a, $08 | 5
    ld [wTextAttr], a
    xor a
    ld bc, 0 * 256 + 3
    ld de, 20 * 256 + 8
    call FillBox
    ld a, [wHgName]
    ld e, a
    ld a, [wHgName + 1]
    ld d, a
    ld a, 5
    ld bc, 1 * 256 + 3
    call HgText
    call HgStatus
    ld a, 6
    ld bc, 1 * 256 + 13
    ld de, wStatusBuf
    call HgText
    xor a
.each:
    push af
    call HgListItem
    pop af
    inc a
    ld hl, wHgCount
    cp [hl]
    jr c, .each
    jp HgListBest

HgListItem:
    ld [wHgT], a
    ld b, 0
.div:
    cp 5
    jr c, .d
    sub 5
    inc b
    jr .div
.d:
    ld c, a
    add a, a
    add a, a
    add a, c                    ; * 3 ... * 4 below
    sub c
    add a, 2
    ld [wHgT + 1], a            ; column: 2 + 4 * (k mod 5)
    ld a, b
    add a, a
    add a, 5
    ld [wHgT + 2], a            ; row: 5 + 2 * (k / 5)
    ld a, [wHgT]
    inc a
    ld hl, wHgBuf
    call Dec2Text
    ld a, [wHgFirst]
    ld b, a
    ld a, [wHgT]
    add a, b
    ld e, a
    ld d, 0
    ld hl, HG_SCORE
    add hl, de
    ld a, [hl]
    and a
    ld a, 6
    jr z, .p
    ld a, 7
.p:
    push af
    ld a, [wHgT + 1]
    ld b, a
    ld a, [wHgT + 2]
    ld c, a
    pop af
    ld de, wHgBuf
    call HgText
    ld a, [wHgT + 1]
    dec a
    ld b, a
    ld a, [wHgT + 2]
    ld c, a
    ld a, [wHgSel]
    ld hl, wHgT
    cp [hl]
    ld a, "@" - 32
    jr z, .put
    xor a
.put:
    ld e, $08 | 7
    jp PutTile

; Row 9: the selected level's par and best.
HgListBest:
    ld a, 5
    ld bc, 0 * 256 + 9
    ld de, TxtHgBlank
    call HgText
    ld a, [wHgFirst]
    ld b, a
    ld a, [wHgSel]
    add a, b
    ld [wHgT + 3], a
    call HgRecord
    inc hl
    inc hl
    ld a, [hl]                  ; par
    ld hl, wHgBuf
    call DecText
    xor a
    ld [hl], a
    ld a, 6
    ld bc, 1 * 256 + 9
    ld de, TxtHgPar
    call HgText
    ld a, 5
    ld bc, 5 * 256 + 9
    ld de, wHgBuf
    call HgText
    ld a, [wHgT + 3]
    ld e, a
    ld d, 0
    ld hl, HG_SCORE
    add hl, de
    ld a, [hl]
    and a
    jr nz, .best
    ld a, 6
    ld bc, 9 * 256 + 9
    ld de, TxtHgNotYet
    jp HgText
.best:
    ld hl, wHgBuf
    call DecText
    xor a
    ld [hl], a
    ld a, 6
    ld bc, 9 * 256 + 9
    ld de, TxtHgBest
    call HgText
    ld a, 7
    ld bc, 14 * 256 + 9
    ld de, wHgBuf
    jp HgText

HgListUpdate:
    ld a, [wJoyRep]
    and $F0
    jr z, .keys
    ld b, a
    ld a, [wHgSel]
    ld [wHgT + 4], a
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
    sub 5
.d:
    bit 7, b
    jr z, .clamp
    add a, 5
.clamp:
    bit 7, a
    jr nz, .keys
    ld hl, wHgCount
    cp [hl]
    jr nc, .keys
    ld [wHgSel], a
    ld a, [wHgT + 4]
    call HgListItem
    ld a, [wHgSel]
    call HgListItem
    call HgListBest
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .a
    ld a, [wHgPack]
    inc a
    cp HG_PACKS
    jr c, .pk
    xor a
.pk:
    ld [wHgPack], a
    xor a
    ld [wHgSel], a
    call HgPackInfo
    call HgListDraw
    ld hl, SfxMove
    jp SfxPlay
.a:
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wHgFirst]
    ld b, a
    ld a, [wHgSel]
    add a, b
    ld [wHgPuz], a
    ld a, 1
    ld [wHgMode], a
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

; ---------------------------------------------------------------- a level
HgLevelEnter:
    ld hl, ShadowOAM
    call HideFrom
    call HgLoad
    xor a
    ld [wHgDone], a
    ld [wHgPause], a
    ld [wHgNewBest], a
    call HgTop
    call HgDrawAll
    jp HgCounts

; Bring in level wHgPuz.
HgLoad:
    ld a, [wHgPuz]
    call HgRecord
    ld d, h
    ld e, l
    push de
    ld hl, wHgLevel
    ld bc, 6
    call MemCopy
    pop de
    ld hl, 6
    add hl, de
    ld d, h
    ld e, l
    ld hl, wHgCell
    ld bc, 80
    call MemCopy
    ld a, [wHgLevel + 4]
    ld [wHgPX], a
    ld a, [wHgLevel + 5]
    ld [wHgPY], a
    xor a
    ld hl, wHgMoves
    ld [hl+], a
    ld [hl+], a
    ld [hl+], a
    ld [hl], a                  ; and wHgPushes
    ld [wHgHistN], a
    ld [wHgHistN + 1], a
    ; centre the map
    ld a, [wHgLevel]
    ld b, a
    ld a, 10
    sub b
    ld [wHgGX], a               ; (20 - 2w) / 2
    ld a, [wHgLevel + 1]
    ld b, a
    ld a, 8
    sub b
    inc a
    ld [wHgGY], a               ; 1 + (16 - 2h) / 2
    ret

; Rows 0 and 17: the level, its par; moves and pushes.
HgTop:
    ld a, 5
    ld bc, 0 * 256 + 0
    ld de, TxtHgBlank
    call HgText
    ld a, 7
    ld bc, 0 * 256 + 0
    ld de, TxtHgTitle
    call HgText
    ld a, [wHgPuz]
    inc a
    ld hl, wHgBuf
    call Dec2Text
    ld a, 5
    ld bc, 7 * 256 + 0
    ld de, wHgBuf
    call HgText
    ld a, 6
    ld bc, 13 * 256 + 0
    ld de, TxtHgPar
    call HgText
    ld a, [wHgLevel + 2]
    ld hl, wHgBuf
    call DecText
    xor a
    ld [hl], a
    ld a, 5
    ld bc, 17 * 256 + 0
    ld de, wHgBuf
    call HgText
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtHgBlank
    call HgText
    ld a, 6
    ld bc, 0 * 256 + 17
    ld de, TxtHgMoves
    call HgText
    ld bc, 10 * 256 + 17
    ld de, TxtHgPush
    jp HgText

; The moves and pushes counts on row 17.
HgCounts:
    ld a, [wHgMoves]
    ld l, a
    ld a, [wHgMoves + 1]
    ld h, a
    ld bc, 6 * 256 + 17
    call HgNum
    ld a, [wHgPushes]
    ld l, a
    ld a, [wHgPushes + 1]
    ld h, a
    ld bc, 17 * 256 + 17
; HL (capped 999) as 3 characters at column B, row C, white.
HgNum:
    push bc
    ld a, h
    and a
    jr nz, .big
    ld a, l
    cp 250
    jr c, .small
.big:
    ld a, 255                   ; (shown as 255 when far too many)
    ld l, a
.small:
    ld a, l
    ld hl, wHgBuf
    call NumText3
    pop bc
    ld a, $08 | 5
    ld [wTextAttr], a
    ld de, wHgBuf
    jp PutText

HgDrawAll:
    ld c, 0
.row:
    ld b, 0
.col:
    push bc
    call HgDrawCell
    pop bc
    inc b
    ld a, [wHgLevel]
    cp b
    jr nz, .col
    inc c
    ld a, [wHgLevel + 1]
    cp c
    jr nz, .row
    ret

; HL = the cell at column B, row C. Keeps BC, DE.
HgCellPtr:
    push de
    ld a, [wHgLevel]
    ld l, c
    ld h, 0
    push bc
    call MulHL
    pop bc
    ld a, b
    add a, l
    ld l, a
    jr nc, .h
    inc h
.h:
    ld de, wHgCell
    add hl, de
    pop de
    ret

; Draw the cell at column B, row C.
HgDrawCell:
    call HgCellPtr
    ld a, [hl]
    ld d, a
    ; the loader?
    ld a, [wHgPX]
    cp b
    jr nz, .notme
    ld a, [wHgPY]
    cp c
    jr nz, .notme
    ld e, 4
    ld a, d
    and 3
    cp 2
    ld a, HG_T_LOADER
    jr nz, .put
    ld a, HG_T_LOADPAD
    jr .put
.notme:
    bit 2, d
    jr z, .nocrate
    ld a, d
    and 3
    cp 2
    ld e, 2
    jr nz, .cr
    ld e, 3
.cr:
    ld a, HG_T_CRATE
    jr .put
.nocrate:
    ld a, d
    and 3
    ld e, 1
    ld a, HG_T_FLOOR
    jr z, .put
    ld a, d
    and 3
    cp 2
    ld a, HG_T_PAD
    jr z, .put
    ld a, d
    and 3
    cp 1
    ld e, 0
    ld a, HG_T_WALL
    jr z, .put
    xor a                       ; outside
.put:
    ld [wHgT], a
    ld a, [wHgGX]
    add a, b
    add a, b
    ld b, a
    ld a, [wHgGY]
    add a, c
    add a, c
    ld c, a
    ld a, [wHgT]
    call PutTile
    inc b
    ld a, [wHgT]
    and a
    jr z, .z1
    inc a
.z1:
    call PutTile
    dec b
    inc c
    ld a, [wHgT]
    and a
    jr z, .z2
    add a, 2
.z2:
    call PutTile
    inc b
    ld a, [wHgT]
    and a
    jr z, .z3
    add a, 3
.z3:
    jp PutTile

; ---------------------------------------------------------------- playing
HgLevelUpdate:
    ld a, [wHgDone]
    and a
    jp nz, HgDoneUpdate
    ld a, [wHgPause]
    and a
    jp nz, HgPauseUpdate
    ld a, [wJoyPressed]
    bit 3, a
    jp nz, HgPauseOpen
    bit 1, a
    jp nz, HgUndo
    ld a, [wJoyRep]
    and $F0
    ret z
    ; the way: 0 right, 1 down, 2 left, 3 up
    ld b, 0
    bit 4, a
    jr nz, .way
    inc b
    bit 7, a
    jr nz, .way
    inc b
    bit 5, a
    jr nz, .way
    inc b
.way:
    ld a, b
    ld [wHgT + 5], a
    jp HgStep

; B, C += the way wHgT+5.
HgOffset:
    ld a, [wHgT + 5]
    and a
    jr nz, .w1
    inc b
    ret
.w1:
    dec a
    jr nz, .w2
    inc c
    ret
.w2:
    dec a
    jr nz, .w3
    dec b
    ret
.w3:
    dec c
    ret

; Z if the cell at B, C is floor or pad with no crate (B, C kept).
HgFree:
    ld a, b
    ld hl, wHgLevel
    cp [hl]
    jr nc, .no
    ld a, c
    inc hl
    cp [hl]
    jr nc, .no
    call HgCellPtr
    ld a, [hl]
    and 7
    cp 2
    jr z, .yes
    and a
    ret
.yes:
    xor a
    ret
.no:
    or 1
    ret

; A step the way wHgT+5, pushing a crate if one is there and can move.
HgStep:
    ld a, [wHgPX]
    ld b, a
    ld a, [wHgPY]
    ld c, a
    call HgOffset
    ld a, b
    ld [wHgT + 1], a            ; the cell stepped onto
    ld a, c
    ld [wHgT + 2], a
    call HgFree
    jr z, .walk
    ; a crate there?
    ld a, b
    ld hl, wHgLevel
    cp [hl]
    jr nc, .bump
    call HgCellPtr
    bit 2, [hl]
    jr z, .bump
    call HgOffset               ; the cell beyond
    call HgFree
    jr nz, .bump
    ; push: the crate moves on
    call HgCellPtr
    set 2, [hl]
    push bc
    call HgDrawCell
    pop bc
    ld a, [wHgT + 1]
    ld b, a
    ld a, [wHgT + 2]
    ld c, a
    call HgCellPtr
    res 2, [hl]
    ld hl, wHgPushes
    inc [hl]
    jr nz, .pd
    inc hl
    inc [hl]
.pd:
    ld a, [wHgT + 5]
    or $80
    call HgRecordMove
    ld hl, SfxFill
    call SfxPlay
    jr .moved
.walk:
    ld a, [wHgT + 5]
    call HgRecordMove
    ld hl, SfxMove
    call SfxPlay
.moved:
    ld hl, wHgMoves
    inc [hl]
    jr nz, .md
    inc hl
    inc [hl]
.md:
    ; the loader moves
    ld a, [wHgPX]
    ld b, a
    ld a, [wHgPY]
    ld c, a
    ld a, [wHgT + 1]
    ld [wHgPX], a
    ld a, [wHgT + 2]
    ld [wHgPY], a
    call HgDrawCell             ; where it was
    ld a, [wHgPX]
    ld b, a
    ld a, [wHgPY]
    ld c, a
    call HgDrawCell             ; where it is
    call HgCounts
    call HgAllLoaded
    jp z, HgCleared
    ret
.bump:
    ld hl, SfxNope
    jp SfxPlay

; Keep move A for undo (dropped when the record is full).
HgRecordMove:
    ld d, a
    ld a, [wHgHistN]
    ld l, a
    ld a, [wHgHistN + 1]
    ld h, a
    ld a, h
    cp HIGH(HG_HIST)
    ret z
    push hl
    ld bc, wHgHist
    add hl, bc
    ld [hl], d
    pop hl
    inc hl
    ld a, l
    ld [wHgHistN], a
    ld a, h
    ld [wHgHistN + 1], a
    ret

; B: take back the last move.
HgUndo:
    ld a, [wHgHistN]
    ld l, a
    ld a, [wHgHistN + 1]
    ld h, a
    or l
    jr nz, .some
    ld hl, SfxNope
    jp SfxPlay
.some:
    dec hl
    ld a, l
    ld [wHgHistN], a
    ld a, h
    ld [wHgHistN + 1], a
    ld bc, wHgHist
    add hl, bc
    ld a, [hl]
    ld [wHgT + 6], a
    and 3
    ld [wHgT + 5], a
    ; the loader steps back; a pushed crate comes back with it
    ld a, [wHgPX]
    ld b, a
    ld a, [wHgPY]
    ld c, a
    ld a, [wHgT + 6]
    bit 7, a
    jr z, .walk
    push bc
    call HgOffset               ; where the crate went
    call HgCellPtr
    res 2, [hl]
    push bc
    pop de
    pop bc
    push bc
    call HgCellPtr
    set 2, [hl]                 ; it is back where the loader stands
    ld b, d
    ld c, e
    call HgDrawCell
    pop bc
    ld hl, wHgPushes
    ld a, [hl]
    sub 1
    ld [hl+], a
    ld a, [hl]
    sbc a, 0
    ld [hl], a
.walk:
    ; the loader goes back the other way
    push bc
    ld a, [wHgT + 5]
    xor 2
    ld [wHgT + 5], a
    call HgOffset
    ld a, b
    ld [wHgPX], a
    ld a, c
    ld [wHgPY], a
    pop bc
    call HgDrawCell
    ld a, [wHgPX]
    ld b, a
    ld a, [wHgPY]
    ld c, a
    call HgDrawCell
    ld hl, wHgMoves
    ld a, [hl]
    sub 1
    ld [hl+], a
    ld a, [hl]
    sbc a, 0
    ld [hl], a
    call HgCounts
    ld hl, SfxErase
    jp SfxPlay

; Z when every crate is on a pad.
HgAllLoaded:
    ld hl, wHgCell
    ld b, 80
    ld c, 0
.l:
    ld a, [hl+]
    and 7
    cp 6                        ; a crate on a pad
    jr nz, .n
    inc c
.n:
    dec b
    jr nz, .l
    ld a, [wHgLevel + 3]
    cp c
    ret

; ---------------------------------------------------------------- cleared
HgCleared:
    ld a, 1
    ld [wHgDone], a
    ld a, [wHgPuz]
    ld e, a
    ld d, 0
    ld hl, HG_SCORE
    add hl, de
    ; fewer pushes (or the first clear) is a new best; moves break a tie
    ld a, [wHgPushes + 1]
    and a
    ld a, 255
    jr nz, .p
    ld a, [wHgPushes]
.p:
    ld b, a
    ld a, [wHgMoves + 1]
    and a
    ld a, 255
    jr nz, .m
    ld a, [wHgMoves]
.m:
    ld c, a
    ld a, [hl]
    and a
    jr z, .new
    cp b
    jr c, .keep
    jr nz, .new
    push hl
    ld de, 30
    add hl, de
    ld a, [hl]
    pop hl
    cp c
    jr c, .keep
    jr z, .keep
.new:
    ld [hl], b
    ld de, 30
    add hl, de
    ld [hl], c
    ld a, 1
    ld [wHgNewBest], a
.keep:
    call SaveGame
    ld hl, SfxSolved
    call SfxPlay
    ld a, 7
    ld bc, 0 * 256 + 0
    ld de, TxtHgDone1
    call HgText
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtHgDone2
    call HgText
    ; PAR! when the pushes match par, else BEST! for a new best
    ld a, [wHgPushes + 1]
    and a
    jr nz, .nopar
    ld a, [wHgPushes]
    ld hl, wHgLevel + 2
    cp [hl]
    jr nz, .nopar
    ld a, 7
    ld bc, 16 * 256 + 17
    ld de, TxtHgParHit
    jp HgText
.nopar:
    ld a, [wHgNewBest]
    and a
    ret z
    ld a, 7
    ld bc, 15 * 256 + 17
    ld de, TxtHgNewBest
    jp HgText

HgDoneUpdate:
    call ShiftDoneKeys
    ret nz
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wHgSel]
    inc a
    ld hl, wHgCount
    cp [hl]
    jr nc, .list
    ld [wHgSel], a
    ld a, [wHgPuz]
    inc a
    ld [wHgPuz], a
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
    ld [wHgMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

; ---------------------------------------------------------------- pause
HgPauseOpen:
    ld a, 1
    ld [wHgPause], a
    ld a, 7
    ld bc, 0 * 256 + 0
    ld de, TxtHgPause1
    call HgText
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtHgPause2
    call HgText
    ld hl, SfxPause
    jp SfxPlay

HgPauseUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .sel
    xor a
    ld [wHgPause], a
    call HgTop
    jp HgCounts
.sel:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .b
    call HgLoad                 ; reset the level
    xor a
    ld [wHgPause], a
    call HgTop
    call HgDrawAll
    call HgCounts
    ld hl, SfxErase
    jp SfxPlay
.b:
    and PAD_B
    ret z
    xor a
    ld [wHgMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay
