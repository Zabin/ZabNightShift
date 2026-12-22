; survey.asm - Sky Survey: picture-logic puzzles (nonograms).
;
; Two screens: the puzzle list (wSvMode 0) and the board (wSvMode 1).
; Board: D-pad moves (repeats), A fills, B marks X, hold A or B and move to
; paint; Start pauses. A line's clue turns grey when the line is right; when
; every line is right the puzzle is solved (each puzzle has one answer).
;
; Cells: 0 empty, 1 filled, 2 X. The puzzle record (tools/games/survey.py)
; is copied to wSvRec when a puzzle opens.

    jp SvEnter
    jp SvUpdate
    jp SvStatus

SECTION "Survey RAM", WRAM0[$D000]
wSvRec:: ds 368
wSvCell:: ds 144
wSvRowOK:: ds 12
wSvColOK:: ds 12
wSvOKN:: ds 1
wSvInit:: ds 1
wSvMode:: ds 1                  ; 0 list, 1 board
wSvPack:: ds 1
wSvSel:: ds 1                   ; position in the pack
wSvPuz:: ds 1                   ; puzzle number (0-47)
wSvFirst:: ds 1                 ; the pack's first puzzle and size
wSvCount:: ds 1
wSvCX:: ds 1
wSvCY:: ds 1
wSvPaint:: ds 1                 ; 0 none, 1 fill, 2 unfill, 3 cross, 4 uncross
wSvFrames:: ds 1
wSvSecs:: ds 2
wSvPause:: ds 1
wSvPSel:: ds 1
wSvDone:: ds 1                  ; 0 playing, 1 revealing, 2 the solved screen
wSvAnim:: ds 1
wSvNewBest:: ds 1
wSvPvDirty:: ds 1
wSvChanged:: ds 1
wSvBuf:: ds 24
wSvK:: ds 1
wSvRun:: ds 1
wSvTmp:: ds 4

SECTION "Survey preview", WRAM0[$D400]
wSvPrev:: ds 144                ; 3x3 tiles of the live preview

DEF SV_W    EQU wSvRec + PZ_W
DEF SV_H    EQU wSvRec + PZ_H
DEF SV_GX   EQU wSvRec + PZ_GX
DEF SV_GY   EQU wSvRec + PZ_GY
DEF SV_RPX  EQU wSvRec + PZ_RPX
DEF SV_CPY  EQU wSvRec + PZ_CPY
DEF SV_PVS  EQU wSvRec + PZ_PVS
DEF SV_PVOX EQU wSvRec + PZ_PVOX
DEF SV_PVOY EQU wSvRec + PZ_PVOY
DEF SV_NAME EQU wSvRec + PZ_NAME
DEF SV_ROWN EQU wSvRec + PZ_ROWN
DEF SV_ROWC EQU wSvRec + PZ_ROWC
DEF SV_COLN EQU wSvRec + PZ_COLN
DEF SV_COLC EQU wSvRec + PZ_COLC
DEF SV_COLS EQU wSvRec + PZ_COLS

SECTION "Survey code", ROMX, BANK[SURVEY_BANK]

; ---------------------------------------------------------------- the menu line
SvStatus:
    ld hl, wSolved
    ld b, NUM_PUZ
    ld c, 0
.count:
    ld a, [hl+]
    and a
    jr z, .no
    inc c
.no:
    dec b
    jr nz, .count
    ld hl, wStatusBuf
    ld de, TxtSolvedN
.copy:
    ld a, [de]
    and a
    jr z, .num
    ld [hl+], a
    inc de
    jr .copy
.num:
    ld a, c
    call SvDec
    ld a, "/"
    ld [hl+], a
    ld a, NUM_PUZ
    call SvDec
    xor a
    ld [hl], a
    ret

; Write A (0-99) at HL as decimal, no leading zero; HL moves on.
SvDec:
    push bc
    call Div10                  ; A tens, B ones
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

; ---------------------------------------------------------------- entering
SvEnter:
    ld hl, $8000
    ld de, SvTiles
    ld bc, SvTilesEnd - SvTiles
    call LoadTiles
    ld de, SvObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, [wSvInit]
    and a
    jr nz, .go
    inc a
    ld [wSvInit], a
    call SvPickStart
.go:
    call SvPackInfo
    ld a, [wSvMode]
    and a
    jp nz, SvBoardEnter
    jp SvListEnter

; First visit: the unfinished puzzle if there is one, else the first unsolved.
SvPickStart:
    ld a, [wResId]
    cp NUM_PUZ
    jr c, .have
    ld hl, wSolved
    xor a
.find:
    ld b, a
    ld a, [hl+]
    and a
    ld a, b
    jr z, .have
    inc a
    cp NUM_PUZ
    jr c, .find
    xor a
.have:
    ld [wSvPuz], a
    ; which pack holds it
    ld c, a
    ld hl, SvPacks
    ld b, 0
.pack:
    ld a, [hl+]                 ; first
    ld e, a
    ld a, [hl+]                 ; count
    add a, e
    inc hl
    inc hl
    inc hl
    ld d, a
    ld a, c
    cp d
    jr c, .found
    inc b
    jr .pack
.found:
    ld a, b
    ld [wSvPack], a
    ld a, c
    sub e
    ld [wSvSel], a
    ret

; wSvFirst / wSvCount from wSvPack; HL = the pack's entry + 3 (its name pointer).
SvPackInfo:
    ld a, [wSvPack]
    ld l, a
    ld h, 0
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, de                  ; * 5
    ld de, SvPacks
    add hl, de
    ld a, [hl+]
    ld [wSvFirst], a
    ld a, [hl+]
    ld [wSvCount], a
    inc hl
    ret

; B = data bank, HL = address of puzzle A's record.
SvPuzAddr:
    ld de, SvPuzTable
SvTableAddr:
    ld l, a
    ld h, 0
    ld b, h
    ld c, l
    add hl, hl
    add hl, bc                  ; * 3
    add hl, de
    ld b, [hl]
    inc hl
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ret

; ---------------------------------------------------------------- the list
DEF LIST_ROW0 EQU 4

SvListEnter:
    ld de, SvSelPals
    xor a
    ld b, 8
    call SetPals
    ld a, $08 | 1
    ld [wTextAttr], a
    ld bc, 1 * 256 + 0
    ld de, TxtSky
    call PutText
    ; total solved, top right
    call SvStatus
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 13 * 256 + 0
    ld de, wStatusBuf + 7
    call PutText
    ; the pack's name and size
    call SvPackInfo
    ld a, [hl+]
    ld e, a
    ld d, [hl]
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 1 * 256 + 2
    call PutText
    inc b
    ld hl, wSvBuf
    call SvSizeText
    ld de, wSvBuf
    ld a, $08 | 2
    ld [wTextAttr], a
    call PutText
    ; every puzzle in the pack: its picture if solved, else its number
    xor a
.each:
    ld [wSvK], a
    call SvListBox
    ld a, [wSvK]
    inc a
    ld hl, wSvCount
    cp [hl]
    jr c, .each
    ld a, $08 | 2
    ld [wTextAttr], a
    ld bc, 0 * 256 + 17
    ld de, TxtSelFoot
    call PutText
    call SvListInfo
    jp SvListCursor

; Column B, row C of box K (wSvK).
SvBoxPos:
    ld a, [wSvK]
    ld c, LIST_ROW0
.r:
    cp 6
    jr c, .col
    sub 6
    inc c
    inc c
    inc c
    jr .r
.col:
    ld b, a
    add a, a
    add a, b
    inc a
    ld b, a
    ret

; Draw box wSvK (LCD off: thumbnails go straight to VRAM).
SvListBox:
    call SvBoxPos
    ld a, [wSvFirst]
    ld hl, wSvK
    add a, [hl]
    ld e, a
    ld d, 0
    ld hl, wSolved
    add hl, de
    ld a, [hl]
    and a
    jr z, .unsolved
    ; thumbnail k into tiles SV_T_THUMB + k*4
    push bc
    ld a, e
    ld de, SvThumbTable
    call SvTableAddr            ; B = bank, HL = tiles
    push bc
    ld a, [wSvK]
    add a, a
    add a, a
    add a, SV_T_THUMB
    ld e, a
    ld d, 0
    sla e
    rl d
    sla e
    rl d
    sla e
    rl d
    sla e
    rl d                        ; * 16
    ld a, d
    add a, $80
    ld d, a
    ld a, l
    ld l, e
    ld e, a
    ld a, h
    ld h, d
    ld d, a                     ; HL = VRAM, DE = source
    pop bc
    ld a, b
    ld bc, 64
    call CopyFromBank
    pop bc
    ld a, [wSvK]
    add a, a
    add a, a
    add a, SV_T_THUMB
    ld e, 4
    push bc
    push af
    call PutTile
    pop af
    pop bc
    inc a
    inc b
    push bc
    push af
    call PutTile
    pop af
    pop bc
    inc a
    dec b
    inc c
    push bc
    push af
    call PutTile
    pop af
    pop bc
    inc a
    inc b
    jp PutTile
.unsolved:
    push bc
    ld a, [wSvK]
    inc a
    call Div10                  ; A tens, B ones
    ld [wSvTmp], a
    ld a, b
    ld [wSvTmp + 1], a
    pop bc
    ld e, $08 | 3
    ld a, [wSvTmp]
    add a, "0" - 32
    push bc
    call PutTile
    pop bc
    inc b
    ld e, $08 | 3
    ld a, [wSvTmp + 1]
    add a, "0" - 32
    push bc
    call PutTile
    pop bc
    dec b
    inc c
    ld e, 3
    xor a
    push bc
    call PutTile
    pop bc
    inc b
    ld e, 3
    xor a
    jp PutTile

; Recolour box wSvK: E = 0 normal, 2 selected (palettes 3/4, 5/6).
SvBoxAttr:
    push de
    call SvBoxPos
    ld a, [wSvFirst]
    ld hl, wSvK
    add a, [hl]
    ld e, a
    ld d, 0
    ld hl, wSolved
    add hl, de
    ld a, [hl]
    pop de
    and a
    ld a, 3
    jr z, .un
    inc a
.un:
    add a, e
    ld e, a
    ; tiles in the top row of an unsolved box come from the font
    ld d, e
    ld a, e
    cp 4
    jr z, .top
    cp 6
    jr z, .top
    set 3, d
.top:
    push bc
    push de
    ld e, d
    call PutAttr
    pop de
    pop bc
    inc b
    push bc
    push de
    ld e, d
    call PutAttr
    pop de
    pop bc
    dec b
    inc c
    push bc
    push de
    call PutAttr
    pop de
    pop bc
    inc b
    jp PutAttr

SvListCursor:
    ld a, [wSvSel]
    ld [wSvK], a
    ld e, 2
    call SvBoxAttr
    call SvBoxPos
    ld a, c
    add a, a
    add a, a
    add a, a
    ld d, a                     ; y
    ld a, b
    add a, a
    add a, a
    add a, a
    ld c, a                     ; x
    ld b, d
    ld a, 10
    jp SvCorners

; Four corner sprites around a box: B = top y, C = left x, A = the box size - 6
; (2 for a cell, 10 for a 2x2 box). Sprites 0-3.
SvCorners:
    ld [wSvTmp + 2], a
    ld hl, ShadowOAM
    push bc
    ld a, b
    sub 2
    ld b, a
    ld a, c
    sub 2
    ld c, a
    ld d, SV_T_CUR
    ld e, 0
    call Obj8
    pop bc
    push bc
    ld a, b
    sub 2
    ld b, a
    ld a, [wSvTmp + 2]
    add a, c
    ld c, a
    ld e, OAM_XFLIP
    call Obj8
    pop bc
    push bc
    ld a, [wSvTmp + 2]
    add a, b
    ld b, a
    ld a, c
    sub 2
    ld c, a
    ld e, OAM_YFLIP
    call Obj8
    pop bc
    ld a, [wSvTmp + 2]
    add a, b
    ld b, a
    ld a, [wSvTmp + 2]
    add a, c
    ld c, a
    ld e, OAM_XFLIP | OAM_YFLIP
    jp Obj8

; Rows 15-16: the chosen puzzle's number and name, and its best time.
SvListInfo:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 15
    ld de, TxtBlank20
    call PutText
    ld bc, 0 * 256 + 16
    ld de, TxtBlank20
    call PutText
    ld a, $08 | 1
    ld [wTextAttr], a
    ld bc, 1 * 256 + 15
    ld de, TxtNo
    call PutText
    ld a, [wSvSel]
    inc a
    ld hl, wSvBuf
    call SvDec2
    ld de, wSvBuf
    call PutText
    inc b
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [wSvFirst]
    ld hl, wSvSel
    add a, [hl]
    ld [wSvPuz], a
    ld e, a
    ld d, 0
    ld hl, wSolved
    add hl, de
    ld a, [hl]
    and a
    jr z, .unknown
    ; the name, from the record
    push bc
    ld a, [wSvPuz]
    call SvPuzAddr
    ld de, PZ_NAME
    add hl, de
    ld d, h
    ld e, l
    ld a, b
    ld hl, wSvBuf
    ld bc, 17
    call CopyFromBank
    pop bc
    ld de, wSvBuf
    call PutText
    ; best time
    ld a, $08 | 2
    ld [wTextAttr], a
    ld bc, 1 * 256 + 16
    ld de, TxtBest
    call PutText
    call SvBestPtr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    jp PutTime
.unknown:
    ld de, TxtUnknown
    call PutText
    ld a, $08 | 2
    ld [wTextAttr], a
    ld bc, 1 * 256 + 16
    ld a, [wResId]
    ld hl, wSvPuz
    cp [hl]
    jr z, .saved
    ld de, TxtNew
    jp PutText
.saved:
    ld de, TxtSaved
    call PutText
    inc b
    ld a, [wResTime]
    ld l, a
    ld a, [wResTime + 1]
    ld h, a
    jp PutTime

; HL = wBest entry of wSvPuz.
SvBestPtr:
    ld a, [wSvPuz]
    ld l, a
    ld h, 0
    add hl, hl
    ld de, wBest
    add hl, de
    ret

; A (1-99) as two digits at HL, then 0.
SvDec2:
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

; "12X12" for the current pack at HL, then 0.
SvSizeText:
    push bc
    push hl
    call SvPackInfo
    dec hl
    ld a, [hl]                  ; size
    pop hl
    push af
    call SvDec
    ld a, "X"
    ld [hl+], a
    pop af
    call SvDec
    xor a
    ld [hl], a
    pop bc
    ret

SvListUpdate:
    ld a, [wJoyRep]
    and $F0
    jr z, .keys
    ld b, a
    ld a, [wSvSel]
    ld [wSvK], a
    push bc
    ld e, 0
    call SvBoxAttr
    pop bc
    ld a, [wSvSel]
    bit 4, b                    ; right
    jr z, .l
    inc a
.l:
    bit 5, b                    ; left
    jr z, .u
    dec a
.u:
    bit 6, b                    ; up
    jr z, .d
    sub 6
.d:
    bit 7, b                    ; down
    jr z, .wrap
    add a, 6
.wrap:
    ; keep it inside the pack: below 0 wraps to the end, past the end to the start
    bit 7, a
    jr z, .hi
    ld hl, wSvCount
    add a, [hl]
    jr .wrap
.hi:
    ld hl, wSvCount
    cp [hl]
    jr c, .ok
    sub [hl]
    jr .hi
.ok:
    ld [wSvSel], a
    call SvListInfo
    call SvListCursor
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    bit 2, a                    ; Select: the next pack
    jr z, .a
    ld a, [wSvPack]
    inc a
    cp NUM_PACKS
    jr c, .p
    xor a
.p:
    ld [wSvPack], a
    xor a
    ld [wSvSel], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxMove
    jp SfxPlay
.a:
    bit 0, a
    jr z, .b
    ld a, [wSvFirst]
    ld hl, wSvSel
    add a, [hl]
    ld [wSvPuz], a
    ld a, 1
    ld [wSvMode], a
    ld [wGameSwap], a
    ld hl, SfxOpen
    jp SfxPlay
.b:
    bit 1, a
    ret z
    ld a, 1
    ld [wGameExit], a
    ld hl, SfxBack
    jp SfxPlay

; ---------------------------------------------------------------- frame
SvUpdate:
    ld a, [wSvMode]
    and a
    jp z, SvListUpdate
    ld a, [wSvDone]
    and a
    jp nz, SvDoneUpdate
    ld a, [wSvPause]
    and a
    jp nz, SvPauseUpdate
    call SvTimer
    ld a, [wJoyPressed]
    bit 3, a                    ; Start: pause
    jp nz, SvPauseOpen
    call SvInput
    call SvCursor
    jp SvPvFlush

; ---------------------------------------------------------------- the board
SvBoardEnter:
    ld de, SvPlayPals
    xor a
    ld b, 8
    call SetPals
    ; the record
    ld a, [wSvPuz]
    call SvPuzAddr
    ld d, h
    ld e, l
    ld a, b
    ld hl, wSvRec
    ld bc, PZ_SIZE
    call CopyFromBank
    ld de, wSvRec + PZ_PAL      ; the reveal colours in palette 6
    ld a, 6
    ld b, 1
    call SetPals
    ; the cells: resume, or start empty
    ld hl, wSvCell
    ld bc, 144
    xor a
    call MemFill
    xor a
    ld [wSvSecs], a
    ld [wSvSecs + 1], a
    ld [wSvFrames], a
    ld [wSvCX], a
    ld [wSvCY], a
    ld [wSvPaint], a
    ld [wSvPause], a
    ld [wSvDone], a
    ld a, [wResId]
    ld hl, wSvPuz
    cp [hl]
    jr nz, .fresh
    ld hl, wSvCell
    ld de, wResCells
    ld bc, 144
    call MemCopy
    ld a, [wResTime]
    ld [wSvSecs], a
    ld a, [wResTime + 1]
    ld [wSvSecs + 1], a
.fresh:
    call SvDrawClues
    call SvDrawCells
    call SvAllLines
    call SvAttrs
    call SvDrawInfo
    call SvPvAll
    ; the preview tiles go to VRAM now (LCD off)
    ld hl, $8000 + SV_T_PREV * 16
    ld de, wSvPrev
    ld bc, 144
    call MemCopy
    xor a
    ld [wSvPvDirty], a
    jp SvCursor

; HL = the shadow map tile at column B, row C.
SvMap:
    jp MapPos

; Clue panels and numbers.
SvDrawClues:
    ; row clues
    ld c, 0
.rows:
    ld a, [SV_H]
    cp c
    jr z, .cols
    ; panel from RPX to GX-1
    ld a, [SV_GY]
    add a, c
    ld [wSvTmp], a              ; map row
    ld a, [SV_RPX]
    ld b, a
.panel:
    ld a, [SV_GX]
    cp b
    jr z, .nums
    push bc
    ld a, [wSvTmp]
    ld c, a
    ld a, SV_T_PANEL
    ld e, 3
    call PutTile
    pop bc
    inc b
    jr .panel
.nums:
    ; n numbers end at GX-1
    ld hl, SV_ROWN
    ld e, c
    ld d, 0
    add hl, de
    ld a, [hl]
    ld [wSvK], a
    push bc
    ld a, c                     ; numbers at ROWC + row*6
    add a, a
    ld e, a
    add a, a
    add a, e
    ld e, a
    ld hl, SV_ROWC
    add hl, de
    ld a, [wSvK]
    and a
    jr nz, .some
    ; an empty line shows 0
    ld a, [SV_GX]
    dec a
    ld b, a
    ld a, [wSvTmp]
    ld c, a
    ld a, SV_T_CLUE
    ld e, 3
    call PutTile
    jr .rnext
.some:
    ld a, [SV_GX]
    ld b, a
    ld a, [wSvK]
    ld e, a
    ld a, b
    sub e
    ld b, a                     ; first column
    ld a, [wSvTmp]
    ld c, a
.rn:
    ld a, [hl+]
    add a, SV_T_CLUE
    push hl
    push bc
    ld e, 3
    call PutTile
    pop bc
    pop hl
    inc b
    ld a, [wSvK]
    dec a
    ld [wSvK], a
    jr nz, .rn
.rnext:
    pop bc
    inc c
    jr .rows
.cols:
    ld b, 0
.col:
    ld a, [SV_W]
    cp b
    ret z
    ld a, [SV_GX]
    add a, b
    ld [wSvTmp], a              ; map column
    ld a, [SV_CPY]
    ld c, a
.cpanel:
    ld a, [SV_GY]
    cp c
    jr z, .cnums
    push bc
    ld a, [wSvTmp]
    ld b, a
    ld a, SV_T_PANEL
    ld e, 3
    call PutTile
    pop bc
    inc c
    jr .cpanel
.cnums:
    ld hl, SV_COLN
    ld e, b
    ld d, 0
    add hl, de
    ld a, [hl]
    ld [wSvK], a
    push bc
    ld a, b
    add a, a
    ld e, a
    add a, a
    add a, e
    ld e, a
    ld d, 0
    ld hl, SV_COLC
    add hl, de
    ld a, [wSvTmp]
    ld b, a
    ld a, [wSvK]
    and a
    jr nz, .csome
    ld a, [SV_GY]
    dec a
    ld c, a
    ld a, SV_T_CLUE
    ld e, 3
    call PutTile
    jr .cnext
.csome:
    ld a, [SV_GY]
    ld c, a
    ld a, [wSvK]
    ld e, a
    ld a, c
    sub e
    ld c, a
.cn:
    ld a, [hl+]
    add a, SV_T_CLUE
    push hl
    push bc
    ld e, 3
    call PutTile
    pop bc
    pop hl
    inc c
    ld a, [wSvK]
    dec a
    ld [wSvK], a
    jr nz, .cn
.cnext:
    pop bc
    inc b
    jr .col

; HL = wSvCell + C * W + B.
SvCellPtr:
    ld a, [SV_W]
    ld e, a
    ld hl, wSvCell
    ld d, 0
    ld a, c
    and a
    jr z, .x
.y:
    add hl, de
    dec a
    jr nz, .y
.x:
    ld e, b
    add hl, de
    ret

; Z if A is 0, 5 or 10.
SvFive:
    and a
    ret z
    cp 5
    ret z
    cp 10
    ret

; The tile for cell B, C into the shadow map (attribute untouched).
SvDrawCell:
    push bc
    call SvCellPtr
    ld a, [hl]
    swap a                      ; state * 16
    ld d, a
    ld a, b
    call SvFive
    jr nz, .t
    inc d
.t:
    ld a, c
    call SvFive
    jr nz, .r
    inc d
    inc d
.r:
    ld a, [SV_W]
    dec a
    cp b
    jr nz, .bot
    set 2, d
.bot:
    ld a, [SV_H]
    dec a
    cp c
    jr nz, .put
    set 3, d
.put:
    ld a, [SV_GX]
    add a, b
    ld b, a
    ld a, [SV_GY]
    add a, c
    ld c, a
    call MapPos
    ld a, d
    add a, SV_T_CELL
    ld [hl], a
    ld a, [wMapDirty]
    or 1
    ld [wMapDirty], a
    pop bc
    ret

SvDrawCells:
    ld c, 0
.y:
    ld b, 0
.x:
    call SvDrawCell
    inc b
    ld a, [SV_W]
    cp b
    jr nz, .x
    inc c
    ld a, [SV_H]
    cp c
    jr nz, .y
    ret

; Attributes of the clues and cells: the cursor's row and column stand out,
; finished lines go grey.
SvAttrs:
    ; row clues and cells
    ld c, 0
.rows:
    ld a, [SV_H]
    cp c
    jr z, .cols
    ld hl, wSvRowOK
    ld e, c
    ld d, 0
    add hl, de
    ld a, [hl]
    and a
    ld d, 5
    jr nz, .ra
    ld a, [wSvCY]
    cp c
    ld d, 3
    jr nz, .ra
    inc d
.ra:
    push bc
    ld a, [SV_GY]
    add a, c
    ld c, a
    ld a, [SV_RPX]
    ld b, a
    call SvAttrPtr
    ld a, [SV_GX]
    ld e, a
    ld a, [SV_RPX]
    ld b, a
    ld a, e
    sub b
    jr z, .cells
    ld b, a
.rl:
    ld [hl], d
    inc hl
    dec b
    jr nz, .rl
.cells:
    pop bc
    push bc
    ld a, [SV_W]
    ld b, a
    ld e, 0                     ; x
.cl:
    ld a, [wSvCY]
    cp c
    jr z, .hi
    ld a, [wSvCX]
    cp e
    jr z, .hi
    ld [hl], 1
    jr .cn
.hi:
    ld [hl], 2
.cn:
    inc hl
    inc e
    dec b
    jr nz, .cl
    pop bc
    inc c
    jr .rows
.cols:
    ld b, 0
.col:
    ld a, [SV_W]
    cp b
    jr z, .done
    ld hl, wSvColOK
    ld e, b
    ld d, 0
    add hl, de
    ld a, [hl]
    and a
    ld d, 5
    jr nz, .ca
    ld a, [wSvCX]
    cp b
    ld d, 3
    jr nz, .ca
    inc d
.ca:
    push bc
    ld a, [SV_GX]
    add a, b
    ld b, a
    ld a, [SV_CPY]
    ld c, a
    call SvAttrPtr
    ld a, [SV_GY]
    ld e, a
    ld a, [SV_CPY]
    ld b, a
    ld a, e
    sub b
    jr z, .cskip
    ld b, a
    ld e, 32
.cv:
    ld [hl], d
    ld a, l
    add a, e
    ld l, a
    jr nc, .nc
    inc h
.nc:
    dec b
    jr nz, .cv
.cskip:
    pop bc
    inc b
    jr .col
.done:
    ld a, [wMapDirty]
    or 2
    ld [wMapDirty], a
    ret

; HL = wMapA + C * 32 + B.
SvAttrPtr:
    push de
    call MapPos
    ld de, wMapA - wMapT
    add hl, de
    pop de
    ret

; ---------------------------------------------------------------- lines
; Check every row and column.
SvAllLines:
    ld c, 0
.r:
    ld a, [SV_H]
    cp c
    jr z, .cols
    call SvCheckRow
    inc c
    jr .r
.cols:
    ld b, 0
.c:
    ld a, [SV_W]
    cp b
    jr z, SvCountOK
    call SvCheckCol
    inc b
    jr .c

SvCountOK:
    ld hl, wSvRowOK
    ld b, 24
    ld c, 0
.l:
    ld a, [hl+]
    add a, c
    ld c, a
    dec b
    jr nz, .l
    ld a, c
    ld [wSvOKN], a
    ret

; Row C against its clue: wSvRowOK[C] = 1 if right. wSvChanged bit 0 if the
; flag changed, bit 1 if the line became right. Keeps BC.
SvCheckRow:
    push bc
    ld a, 1
    ld [wSvTmp], a              ; stride
    ld a, [SV_W]
    ld [wSvTmp + 1], a          ; length
    ld hl, SV_ROWN
    ld e, c
    ld d, 0
    add hl, de
    ld a, [hl]
    ld [wSvK], a
    ld a, c
    add a, a
    ld e, a
    add a, a
    add a, e                    ; * 6
    ld e, a
    ld hl, SV_ROWC
    add hl, de
    push hl
    ld b, 0
    call SvCellPtr
    pop de
    call SvMatch
    pop bc
    ld hl, wSvRowOK
    jr SvSetOK

; Column B against its clue (as SvCheckRow).
SvCheckCol:
    push bc
    ld a, [SV_W]
    ld [wSvTmp], a
    ld a, [SV_H]
    ld [wSvTmp + 1], a
    ld hl, SV_COLN
    ld e, b
    ld d, 0
    add hl, de
    ld a, [hl]
    ld [wSvK], a
    ld a, b
    add a, a
    ld e, a
    add a, a
    add a, e
    ld e, a
    ld hl, SV_COLC
    add hl, de
    push hl
    ld c, 0
    call SvCellPtr
    pop de
    call SvMatch
    pop bc
    ld hl, wSvColOK
    push af
    ld e, b
    jr SvSetOK2

; HL = the flags (rows), C = the line, A = 1/0 new value.
SvSetOK:
    push af
    ld e, c
SvSetOK2:
    ld d, 0
    add hl, de
    pop af
    cp [hl]
    ret z
    ld [hl], a
    ld e, a
    ld a, [wSvChanged]
    or 1
    bit 0, e
    jr z, .st
    or 2
.st:
    ld [wSvChanged], a
    ret

; A = 1 if the cells from HL (step wSvTmp, wSvTmp+1 of them) have runs of
; filled cells equal to the wSvK numbers at DE, else 0.
SvMatch:
    xor a
    ld [wSvRun], a
    ld c, 0                     ; numbers matched
    ld a, [wSvTmp + 1]
    ld b, a
.loop:
    ld a, [hl]
    cp 1
    jr nz, .gap
    ld a, [wSvRun]
    inc a
    ld [wSvRun], a
    jr .next
.gap:
    call .close
.next:
    ld a, [wSvTmp]
    add a, l
    ld l, a
    jr nc, .nc
    inc h
.nc:
    dec b
    jr nz, .loop
    call .close
    ld a, [wSvK]
    cp c
    ld a, 0
    ret nz
    inc a
    ret
.close:                         ; a run ended: it must be the next number
    ld a, [wSvRun]
    and a
    ret z
    push hl
    ld hl, wSvK
    ld a, c
    cp [hl]
    jr nc, .fail
    ld a, [de]
    ld hl, wSvRun
    cp [hl]
    jr nz, .fail
    inc de
    inc c
    xor a
    ld [hl], a
    pop hl
    ret
.fail:
    pop hl
    add sp, 2                   ; leave SvMatch with 0
    xor a
    ret

; ---------------------------------------------------------------- changing cells
; HL = the cell under the cursor.
SvCurPtr:
    ld a, [wSvCX]
    ld b, a
    ld a, [wSvCY]
    ld c, a
    jp SvCellPtr

; Cell B, C becomes A.
SvSetCell:
    ld [wSvTmp + 2], a
    push bc
    call SvCellPtr
    pop bc
    ld e, [hl]                  ; old
    ld a, [wSvTmp + 2]
    ld [hl], a
    push de
    call SvDrawCell
    pop de
    ; filled-ness changed?
    ld a, e
    cp 1
    ld a, 0
    jr nz, .o
    inc a
.o:
    ld d, a
    ld a, [wSvTmp + 2]
    cp 1
    ld a, 0
    jr nz, .n
    inc a
.n:
    cp d
    ret z
    push bc
    and a
    jr z, .off
    ld a, 3
.off:
    call SvPlot
    ld a, 1
    ld [wSvPvDirty], a
    pop bc
    xor a
    ld [wSvChanged], a
    call SvCheckRow
    call SvCheckCol
    ld a, [wSvChanged]
    and a
    ret z
    push af
    call SvCountOK
    call SvAttrs
    pop af
    bit 1, a
    jr z, .solved
    ld hl, SfxLine
    call SfxPlay
.solved:
    ld a, [SV_W]
    ld b, a
    ld a, [SV_H]
    add a, b
    ld b, a
    ld a, [wSvOKN]
    cp b
    ret nz
    jp SvSolve

; Paint the cell under the cursor in the current mode.
SvApply:
    call SvCurPtr
    ld a, [wSvPaint]
    cp 1
    jr z, .fill
    cp 2
    jr z, .unfill
    cp 3
    jr z, .cross
    cp 4
    jr z, .uncross
    ret
.fill:
    ld a, [hl]
    and a
    ret nz
    ld hl, SfxFill
    call SfxPlay
    ld a, 1
    jr .set
.unfill:
    ld a, [hl]
    cp 1
    ret nz
    jr .clear
.cross:
    ld a, [hl]
    and a
    ret nz
    ld hl, SfxCross
    call SfxPlay
    ld a, 2
    jr .set
.uncross:
    ld a, [hl]
    cp 2
    ret nz
.clear:
    ld hl, SfxErase
    call SfxPlay
    xor a
.set:
    push af
    call SvCurPtr               ; B, C = the cursor
    pop af
    jp SvSetCell

SvInput:
    ld a, [wJoyHeld]
    and PAD_A | PAD_B
    jr nz, .held
    xor a
    ld [wSvPaint], a
.held:
    ld a, [wJoyPressed]
    bit 0, a
    jr z, .b
    call SvCurPtr
    ld a, [hl]
    ld e, 2
    cp 1
    jr z, .setp
    ld e, 1
    and a
    jr z, .setp
    ld e, 0
    jr .setp
.b:
    bit 1, a
    jr z, .move
    call SvCurPtr
    ld a, [hl]
    ld e, 4
    cp 2
    jr z, .setp
    ld e, 3
    and a
    jr z, .setp
    ld e, 0
.setp:
    ld a, e
    ld [wSvPaint], a
    call SvApply
    ld a, [wSvDone]
    and a
    ret nz
.move:
    ld a, [wJoyRep]
    and $F0
    ret z
    ld b, a
    ld a, [wSvCX]
    bit 4, b
    jr z, .l
    inc a
    ld hl, SV_W
    cp [hl]
    jr c, .l
    xor a
.l:
    bit 5, b
    jr z, .x
    and a
    jr nz, .l1
    ld a, [SV_W]
.l1:
    dec a
.x:
    ld [wSvCX], a
    ld a, [wSvCY]
    bit 7, b
    jr z, .u
    inc a
    ld hl, SV_H
    cp [hl]
    jr c, .u
    xor a
.u:
    bit 6, b
    jr z, .y
    and a
    jr nz, .u1
    ld a, [SV_H]
.u1:
    dec a
.y:
    ld [wSvCY], a
    call SvAttrs
    ld a, [wSvPaint]
    and a
    jr nz, .paint
    ld a, $42
    jp SfxDrum
.paint:
    jp SvApply

SvCursor:
    ld a, [wSvDone]
    and a
    jr z, .show
    ld hl, ShadowOAM
    jp HideFrom
.show:
    ld a, [SV_GY]
    ld hl, wSvCY
    add a, [hl]
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [SV_GX]
    ld hl, wSvCX
    add a, [hl]
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, 2
    jp SvCorners

SvTimer:
    ld hl, wSvFrames
    inc [hl]
    ld a, [hl]
    cp 60
    ret c
    ld [hl], 0
    ld hl, wSvSecs
    inc [hl]
    jr nz, SvShowTime
    inc hl
    inc [hl]
    jr nz, SvShowTime
    ld a, $FF                   ; stop at 65535
    ld [hl-], a
    ld [hl], a
SvShowTime:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [wSvSecs]
    ld l, a
    ld a, [wSvSecs + 1]
    ld h, a
    ld bc, 0 * 256 + 4
    jp PutTime

; The box at the top left: number, size, preview, time.
SvDrawInfo:
    ld a, 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, 8 * 256 + 6
    xor a
    call FillBox
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtNo
    call PutText
    ld a, [wSvPuz]
    ld hl, wSvFirst
    sub [hl]
    inc a
    ld hl, wSvBuf
    call SvDec2
    ld de, wSvBuf
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld hl, wSvBuf
    ld a, [SV_W]
    call SvDec
    ld a, "X"
    ld [hl+], a
    ld a, [SV_H]
    call SvDec
    xor a
    ld [hl], a
    ld bc, 0 * 256 + 1
    ld de, wSvBuf
    call PutText
    ld bc, 0 * 256 + 3
    ld de, TxtTime
    call PutText
    call SvShowTime
    ; the preview, 3x3 tiles at columns 5-7, rows 0-2
    ld c, 0
    ld a, SV_T_PREV
.py:
    ld b, 5
.px:
    push af
    push bc
    ld e, 0
    call PutTile
    pop bc
    pop af
    inc a
    inc b
    push af
    ld a, b
    cp 8
    jr nz, .pn
    pop af
    inc c
    push af
    ld a, c
    cp 3
    jr z, .pd
    pop af
    jr .py
.pn:
    pop af
    jr .px
.pd:
    pop af
    ret

; ---------------------------------------------------------------- the preview
SvPvAll:
    ld hl, wSvPrev
    ld bc, 144
    xor a
    call MemFill
    ld c, 0
.y:
    ld b, 0
.x:
    push bc
    call SvCellPtr
    pop bc
    ld a, [hl]
    cp 1
    jr nz, .n
    push bc
    ld a, 3
    call SvPlot
    pop bc
.n:
    inc b
    ld a, [SV_W]
    cp b
    jr nz, .x
    inc c
    ld a, [SV_H]
    cp c
    jr nz, .y
    ret

; Cell B, C in the preview: A = 3 on, 0 off.
SvPlot:
    ld [wSvTmp + 3], a
    ld a, [SV_PVS]
    ld d, a
    ld e, a
    ; px0 = PVOX + B * s
    ld a, [SV_PVOX]
.mx:
    add a, b
    dec d
    jr nz, .mx
    ld [wSvTmp + 1], a
    ld d, e
    ld a, [SV_PVOY]
.my:
    add a, c
    dec d
    jr nz, .my
    ld [wSvTmp + 2], a          ; py0
    ld a, e
    ld [wSvBuf], a              ; j counter
.j:
    ld a, e
    ld [wSvBuf + 1], a          ; i counter
    ld a, [wSvTmp + 1]
    ld d, a
.i:
    push de
    ld a, [wSvTmp + 2]
    ld e, a
    call SvPx
    pop de
    inc d
    ld hl, wSvBuf + 1
    dec [hl]
    jr nz, .i
    ld hl, wSvTmp + 2
    inc [hl]
    ld hl, wSvBuf
    dec [hl]
    jr nz, .j
    ret

; Pixel D, E of the preview on or off (wSvTmp+3).
SvPx:
    ld a, e
    and $F8
    rrca
    rrca
    rrca
    ld b, a
    add a, a
    add a, b                    ; tile row * 3
    ld b, a
    ld a, d
    rrca
    rrca
    rrca
    and $1F
    add a, b
    swap a                      ; * 16
    ld b, a
    ld a, e
    and 7
    add a, a
    add a, b
    ld l, a
    ld h, HIGH(wSvPrev)
    ld a, d
    and 7
    ld b, $80
    jr z, .m
.sh:
    srl b
    dec a
    jr nz, .sh
.m:
    ld a, [wSvTmp + 3]
    and a
    jr z, .clr
    ld a, [hl]
    or b
    ld [hl+], a
    ld a, [hl]
    or b
    ld [hl], a
    ret
.clr:
    ld a, b
    cpl
    ld b, a
    ld a, [hl]
    and b
    ld [hl+], a
    ld a, [hl]
    and b
    ld [hl], a
    ret

SvPvFlush:
    ld a, [wSvPvDirty]
    and a
    ret z
    ld hl, wSvPrev
    ld de, $8000 + SV_T_PREV * 16
    ld b, 9
    ld c, 0
    call QueueVram
    ret c
    xor a
    ld [wSvPvDirty], a
    ret

; ---------------------------------------------------------------- pause
SvPauseOpen:
    ld a, 1
    ld [wSvPause], a
    xor a
    ld [wSvPSel], a
    xor a
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, 8 * 256 + 6
    xor a
    call FillBox
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtPaused
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 1 * 256 + 2
    ld de, TxtResume
    call PutText
    ld bc, 1 * 256 + 3
    ld de, TxtRestart
    call PutText
    ld bc, 1 * 256 + 4
    ld de, TxtClearX
    call PutText
    ld bc, 1 * 256 + 5
    ld de, TxtQuit
    call PutText
    call SvPausePtr
    ld hl, SfxPause
    jp SfxPlay

SvPausePtr:
    ld c, 2
.l:
    ld a, [wSvPSel]
    add a, 2
    cp c
    ld a, "@" - 32
    jr z, .p
    xor a
.p:
    ld b, 0
    ld e, $08 | 7
    push bc
    call PutTile
    pop bc
    inc c
    ld a, c
    cp 6
    jr nz, .l
    ret

SvPauseUpdate:
    ld a, [wJoyRep]
    and PAD_UP | PAD_DOWN
    jr z, .keys
    ld b, a
    ld a, [wSvPSel]
    bit 6, b
    jr z, .dn
    dec a
    jr .set
.dn:
    inc a
.set:
    and 3
    ld [wSvPSel], a
    call SvPausePtr
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    and PAD_B | PAD_START
    jr nz, SvPauseClose
    ld a, [wJoyPressed]
    bit 0, a
    ret z
    ld a, [wSvPSel]
    and a
    jr z, SvPauseClose
    cp 1
    jr z, .restart
    cp 2
    jr z, .clearx
    ; quit: keep the grid to come back to
    call SvSaveResume
    xor a
    ld [wSvMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay
.restart:
    ld hl, wSvCell
    ld bc, 144
    xor a
    call MemFill
    xor a
    ld [wSvSecs], a
    ld [wSvSecs + 1], a
    ld [wSvFrames], a
    call SvPvAll
    ld a, 1
    ld [wSvPvDirty], a
    jr .redraw
.clearx:
    ld hl, wSvCell
    ld b, 144
.cx:
    ld a, [hl]
    cp 2
    jr nz, .cn
    xor a
    ld [hl], a
.cn:
    inc hl
    dec b
    jr nz, .cx
.redraw:
    call SvDrawCells
    call SvAllLines
    call SvAttrs
    ; fall through
SvPauseClose:
    xor a
    ld [wSvPause], a
    ld [wSvPaint], a
    call SvDrawInfo
    ld hl, SfxPause
    jp SfxPlay

SvSaveResume:
    ld a, [wSvPuz]
    ld [wResId], a
    ld hl, wResCells
    ld de, wSvCell
    ld bc, 144
    call MemCopy
    ld a, [wSvSecs]
    ld [wResTime], a
    ld a, [wSvSecs + 1]
    ld [wResTime + 1], a
    jp SaveGame

; ---------------------------------------------------------------- solved
SvSolve:
    ld a, 1
    ld [wSvDone], a
    xor a
    ld [wSvAnim], a
    ld [wSvNewBest], a
    ld [wSvPaint], a
    ld hl, SfxSolved
    call SfxPlay
    ld a, [wSvPuz]
    ld e, a
    ld d, 0
    ld hl, wSolved
    add hl, de
    ld a, [hl]
    ld [hl], 1
    and a
    jr z, .best                 ; first time: this is the best
    call SvBestPtr
    ld a, [hl+]
    ld e, a
    ld d, [hl]
    ld a, d
    or e
    jr z, .best
    ld a, [wSvSecs + 1]
    cp d
    jr c, .best
    jr nz, .keep
    ld a, [wSvSecs]
    cp e
    jr nc, .keep
.best:
    call SvBestPtr
    ld a, [wSvSecs]
    ld [hl+], a
    ld a, [wSvSecs + 1]
    ld [hl], a
    ld a, 1
    ld [wSvNewBest], a
.keep:
    ld a, [wResId]
    ld hl, wSvPuz
    cp [hl]
    jr nz, .save
    ld a, $FF
    ld [wResId], a
.save:
    jp SaveGame

SvDoneUpdate:
    call SvCursor
    ld a, [wSvDone]
    cp 2
    jr z, .keys
    ; reveal a row every 3 frames
    ld a, [wFrame]
    ld b, 3
.m:
    sub b
    jr nc, .m
    add a, b
    ret nz
    ld a, [wSvAnim]
    ld c, a
    ld b, 0
.cell:
    push bc
    call SvCellPtr
    ld de, SV_COLS - wSvCell
    add hl, de
    ld a, [hl]
    add a, SV_T_REV
    push af
    ld a, [SV_GX]
    add a, b
    ld b, a
    ld a, [SV_GY]
    add a, c
    ld c, a
    pop af
    ld e, 6
    call PutTile
    pop bc
    inc b
    ld a, [SV_W]
    cp b
    jr nz, .cell
    ld hl, wSvAnim
    inc [hl]
    ld a, [SV_H]
    cp [hl]
    ret nz
    ld a, 2
    ld [wSvDone], a
    jp SvSolvedScreen
.keys:
    ld a, [wJoyPressed]
    bit 0, a
    jr z, .b
    ; the next puzzle in the pack, or the list after the last
    ld a, [wSvSel]
    inc a
    ld hl, wSvCount
    cp [hl]
    jr nc, .list
    ld [wSvSel], a
    ld hl, wSvPuz
    inc [hl]
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxOpen
    jp SfxPlay
.b:
    bit 1, a
    ret z
.list:
    xor a
    ld [wSvMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

; Everything but the picture is cleared; the name and times go round it.
SvSolvedScreen:
    ld c, 0
.row:
    ld b, 0
.col:
    ; inside the grid? keep
    ld a, [SV_GX]
    ld d, a
    ld a, b
    cp d
    jr c, .clear
    ld a, [SV_W]
    add a, d
    ld d, a
    ld a, b
    cp d
    jr nc, .clear
    ld a, [SV_GY]
    ld d, a
    ld a, c
    cp d
    jr c, .clear
    ld a, [SV_H]
    add a, d
    ld d, a
    ld a, c
    cp d
    jr c, .next
.clear:
    push bc
    xor a
    ld e, a
    call PutTile
    pop bc
.next:
    inc b
    ld a, b
    cp 20
    jr nz, .col
    inc c
    ld a, c
    cp 18
    jr nz, .row
    ; texts
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 1 * 256 + 1
    ld de, TxtNo
    call PutText
    ld a, [wSvSel]
    inc a
    ld hl, wSvBuf
    call SvDec2
    ld de, wSvBuf
    call PutText
    inc b
    ld de, TxtSolved
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 1 * 256 + 3
    ld de, SV_NAME
    call PutText
    ld bc, 0 * 256 + 7
    ld de, TxtTime
    call PutText
    ld a, [wSvSecs]
    ld l, a
    ld a, [wSvSecs + 1]
    ld h, a
    ld bc, 0 * 256 + 8
    call PutTime
    ld bc, 0 * 256 + 10
    ld de, TxtBest
    call PutText
    call SvBestPtr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld bc, 0 * 256 + 11
    call PutTime
    ld a, [wSvNewBest]
    and a
    jr z, .keys
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 12
    ld de, TxtNewBest
    call PutText
.keys:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 15
    ld de, TxtNext
    call PutText
    ld bc, 0 * 256 + 16
    ld de, TxtList
    jp PutText
