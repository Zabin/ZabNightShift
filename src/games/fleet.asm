; fleet.asm - Fleet Plot: find the satellites from row and column counts.
;
; List (wFlMode 0): the pack's skies; Select the next pack, A opens, B menu.
; Board (wFlMode 1): the d-pad moves; A marks a satellite cell (again clears
; it), B marks open sky; hold A or B and move to paint. Start pauses.
; Pieces join up as they are marked; pieces that touch at a corner turn red.
; A count dims when its line is full and turns red when it is over.
; Quitting keeps the sky: opening it again carries on.
;
; The marks live in a 12x12 array with a border of empty cells, so a cell's
; neighbours are always at -13 -12 -11 -1 +1 +11 +12 +13.

    jp FlEnter
    jp FlUpdate
    jp FlStatus

DEF FL_SCORE EQU wScores2 + 96  ; found bits (6 bytes), then best time per sky (2 each)
DEF FL_BEST  EQU FL_SCORE + 6
DEF FL_GX    EQU 1
DEF FL_GY    EQU 4
DEF FL_W     EQU 12             ; the mark array's width

SECTION "Fleet RAM", WRAM0[$D000]
wFlMark:: ds 144                ; 0 unknown, 1 satellite, 2 sky; bit 7 a revealed cell
wFlSky:: ds 128                 ; the sky's record (see FlData)
wFlFound:: ds 5                 ; complete ships found, by length (1-4)
wFlInit:: ds 1
wFlMode:: ds 1
wFlPack:: ds 1
wFlSel:: ds 1
wFlPuz:: ds 1
wFlFirst:: ds 1
wFlCount:: ds 1
wFlN:: ds 1                     ; the sky's size (8 or 10)
wFlName:: ds 2
wFlCX:: ds 1
wFlCY:: ds 1
wFlPaint:: ds 1                 ; 0 none, 1 satellite, 2 clear satellite, 3 sky, 4 clear sky
wFlDone:: ds 1
wFlPause:: ds 1
wFlFrames:: ds 1
wFlSecs:: ds 2
wFlNewBest:: ds 1
wFlResPuz:: ds 1
wFlT:: ds 8
wFlBuf:: ds 24

SECTION "Fleet code", ROMX, BANK[FLEET_BANK]

; ---------------------------------------------------------------- status
FlStatus:
    call FlSolvedCount
    ld c, a
    ld hl, wStatusBuf
    ld de, TxtFlFound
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
    ld de, TxtFlOf
.c2:
    ld a, [de]
    ld [hl+], a
    inc de
    and a
    jr nz, .c2
    ret

FlSolvedCount:
    ld hl, FL_SCORE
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

; HL = the found byte of sky A, B = its bit mask.
FlSolvedBit:
    ld c, a
    srl a
    srl a
    srl a
    ld e, a
    ld d, 0
    ld hl, FL_SCORE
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

FlIsSolved:
    call FlSolvedBit
    ld a, [hl]
    and b
    ret

FlBestPtr:
    ld l, a
    ld h, 0
    add hl, hl
    ld de, FL_BEST
    add hl, de
    ret

; ---------------------------------------------------------------- entering
FlEnter:
    ld hl, $8000
    ld de, FlTiles
    ld bc, FlTilesEnd - FlTiles
    call LoadTiles
    ld de, FlPals
    xor a
    ld b, 8
    call SetPals
    ld de, FlObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, [wFlInit]
    and a
    jr nz, .go
    inc a
    ld [wFlInit], a
    ld a, $FF
    ld [wFlResPuz], a
    call ShiftPuz               ; a Full Shift: straight to its task
    jr nc, .go
    ld [wFlPuz], a
    ld [wFlSel], a
    ld a, 1
    ld [wFlMode], a
.go:
    call FlPackInfo
    ld a, [wFlMode]
    and a
    jp nz, FlBoardEnter
    jp FlListEnter

FlUpdate:
    ld a, [wFlMode]
    and a
    jp z, FlListUpdate
    jp FlBoardUpdate

FlPackInfo:
    ld a, [wFlPack]
    ld l, a
    add a, a
    add a, a
    add a, l
    ld e, a
    ld d, 0
    ld hl, FlPacks
    add hl, de
    ld a, [hl+]
    ld [wFlFirst], a
    ld a, [hl+]
    ld [wFlCount], a
    inc hl                      ; (the size comes with each sky)
    ld a, [hl+]
    ld [wFlName], a
    ld a, [hl]
    ld [wFlName + 1], a
    ret

; Text DE at column B, row C in palette A (A kept).
FlText:
    or $08
    ld [wTextAttr], a
    push af
    call PutText
    pop af
    ret

; ---------------------------------------------------------------- the list
FlListEnter:
    ld hl, ShadowOAM
    call HideFrom
    ld a, 4
    ld bc, 1 * 256 + 1
    ld de, TxtFlTitle
    call FlText
    ld a, 2
    ld bc, 0 * 256 + 17
    ld de, TxtFlListFoot
    call FlText
    jp FlListDraw

FlListDraw:
    ld a, $08 | 2
    ld [wTextAttr], a
    xor a
    ld bc, 0 * 256 + 3
    ld de, 20 * 256 + 13
    call FillBox
    ld a, [wFlName]
    ld e, a
    ld a, [wFlName + 1]
    ld d, a
    ld a, 2
    ld bc, 1 * 256 + 3
    call FlText
    call FlStatus
    ld a, 3
    ld bc, 1 * 256 + 13
    ld de, wStatusBuf
    call FlText
    xor a
.each:
    push af
    call FlListItem
    pop af
    inc a
    ld hl, wFlCount
    cp [hl]
    jr c, .each
    jp FlListBest

FlListItem:
    ld [wFlT], a
    and 3
    add a, a
    add a, a
    add a, 3
    ld [wFlT + 1], a
    ld a, [wFlT]
    srl a
    srl a
    add a, a
    add a, 5
    ld [wFlT + 2], a
    ld a, [wFlT]
    inc a
    ld hl, wFlBuf
    call Dec2Text
    ld a, [wFlFirst]
    ld b, a
    ld a, [wFlT]
    add a, b
    call FlIsSolved
    ld a, 3
    jr z, .p
    ld a, 4
.p:
    push af
    ld a, [wFlT + 1]
    ld b, a
    ld a, [wFlT + 2]
    ld c, a
    pop af
    ld de, wFlBuf
    call FlText
    ld a, [wFlT + 1]
    dec a
    ld b, a
    ld a, [wFlT + 2]
    ld c, a
    ld a, [wFlSel]
    ld hl, wFlT
    cp [hl]
    ld a, "@" - 32
    jr z, .put
    xor a
.put:
    ld e, $08 | 4
    jp PutTile

FlListBest:
    ld a, [wFlFirst]
    ld b, a
    ld a, [wFlSel]
    add a, b
    call FlBestPtr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    or h
    jr nz, .time
    ld a, 2
    ld bc, 1 * 256 + 15
    ld de, TxtFlNotYet
    call FlText
    ld bc, 11 * 256 + 15
    ld de, TxtFlBlank + 11
    jp FlText
.time:
    push hl
    ld a, 2
    ld bc, 1 * 256 + 15
    ld de, TxtFlBest
    call FlText
    ld a, " " - 32
    ld e, $08 | 2
    call PutTile
    ld a, $08 | 4
    ld [wTextAttr], a
    pop hl
    ld bc, 6 * 256 + 15
    jp PutTime

FlListUpdate:
    ld a, [wJoyRep]
    and $F0
    jr z, .keys
    ld b, a
    ld a, [wFlSel]
    ld [wFlT + 3], a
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
    jr nz, .keys
    ld hl, wFlCount
    cp [hl]
    jr nc, .keys
    ld [wFlSel], a
    ld a, [wFlT + 3]
    call FlListItem
    ld a, [wFlSel]
    call FlListItem
    call FlListBest
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .a
    ld a, [wFlPack]
    inc a
    cp FL_PACKS
    jr c, .pk
    xor a
.pk:
    ld [wFlPack], a
    xor a
    ld [wFlSel], a
    call FlPackInfo
    call FlListDraw
    ld hl, SfxMove
    jp SfxPlay
.a:
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wFlFirst]
    ld b, a
    ld a, [wFlSel]
    add a, b
    ld [wFlPuz], a
    ld a, 1
    ld [wFlMode], a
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
FlBoardEnter:
    ld a, [wFlResPuz]
    ld b, a
    ld a, [wFlPuz]
    cp b
    jr z, .kept
    ld [wFlResPuz], a
    call FlLoad
.kept:
    ld a, [wFlSky]
    ld [wFlN], a
    xor a
    ld [wFlDone], a
    ld [wFlPause], a
    ld [wFlNewBest], a
    ld [wFlPaint], a
    ld a, 4
    ld bc, 1 * 256 + 1
    ld de, TxtFlTitle
    call FlText
    ld a, 3
    ld bc, 13 * 256 + 1
    ld de, TxtFlSky
    call FlText
    ld a, [wFlSel]
    inc a
    ld hl, wFlBuf
    call Dec2Text
    ld a, 2
    ld bc, 17 * 256 + 1
    ld de, wFlBuf
    call FlText
    ld a, 3
    ld bc, 13 * 256 + 3
    ld de, TxtFlFleet
    call FlText
    ld bc, 13 * 256 + 13
    ld de, TxtFlTime
    call FlText
    ld bc, 1 * 256 + 15
    ld de, TxtFlBest
    call FlText
    ld a, [wFlPuz]
    call FlBestPtr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    or h
    jr nz, .bt
    ld a, 3
    ld bc, 6 * 256 + 15
    ld de, TxtFlNone
    call FlText
    jr .help
.bt:
    ld a, $08 | 4
    ld [wTextAttr], a
    ld bc, 6 * 256 + 15
    call PutTime
.help:
    call FlHelp
    call FlDrawAll
    call FlDrawTime
    jp FlCursor

; Bring in sky wFlPuz: its record, then the marks (revealed cells set).
FlLoad:
    ld a, [wFlPuz]
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                  ; * 128
    ld de, FlData
    add hl, de
    ld d, h
    ld e, l
    ld hl, wFlSky
    ld bc, 128
    call MemCopy
FlReset:
    ld hl, wFlMark
    ld bc, 144
    xor a
    call MemFill
    ld a, [wFlSky]
    ld [wFlN], a
    ld hl, wFlSky + FL_CELLS
    ld c, 0                     ; row
.row:
    ld b, 0                     ; column
.col:
    ld a, [hl+]
    and $70
    jr z, .next
    push hl
    swap a
    dec a                       ; the kind
    ld d, 2                     ; sky
    jr z, .k
    ld d, 1
.k:
    ld a, d
    or $80
    push af
    call FlMarkPtr
    pop af
    ld [hl], a
    pop hl
.next:
    inc b
    ld a, [wFlN]
    cp b
    jr nz, .col
    inc c
    cp c
    jr nz, .row
    xor a
    ld [wFlSecs], a
    ld [wFlSecs + 1], a
    ld [wFlFrames], a
    ld [wFlCX], a
    ld [wFlCY], a
    ret

; HL = the mark of column B, row C. Keeps BC, DE.
FlMarkPtr:
    push de
    ld a, c
    inc a
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl                  ; * 4
    ld d, h
    ld e, l
    add hl, hl                  ; * 8
    add hl, de                  ; * 12
    ld a, b
    inc a
    ld e, a
    ld d, 0
    add hl, de
    ld de, wFlMark
    add hl, de
    pop de
    ret

; HL = the sky record's cell byte for column B, row C. Keeps BC.
FlCellPtr:
    ld a, [wFlN]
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
    ld de, wFlSky + FL_CELLS
    add hl, de
    ret

FlHelp:
    ld a, 3
    ld bc, 0 * 256 + 16
    ld de, TxtFlKeys1
    call FlText
    ld bc, 0 * 256 + 17
    ld de, TxtFlKeys2
    jp FlText

FlDrawTime:
    ld a, $08 | 2
    ld [wTextAttr], a
    ld a, [wFlSecs]
    ld l, a
    ld a, [wFlSecs + 1]
    ld h, a
    ld bc, 13 * 256 + 14
    jp PutTime

; ---------------------------------------------------------------- drawing
FlDrawAll:
    ld c, 0
.row:
    ld b, 0
.col:
    push bc
    call FlDrawCell
    pop bc
    inc b
    ld a, [wFlN]
    cp b
    jr nz, .col
    inc c
    cp c
    jr nz, .row
    call FlDrawCounts
    jp FlDrawFleet

; 1 in A (and NZ) if the mark at HL is a satellite.
FlSatAt:
    ld a, [hl]
    and 3
    cp 1
    jr z, .yes
    xor a
    ret
.yes:
    ld a, 1
    and a
    ret

; Draw the cell at column B, row C.
FlDrawCell:
    call FlMarkPtr
    ld a, [hl]
    bit 7, a
    jr z, .player
    ; a revealed cell: its kind's tile in amber
    push hl
    call FlCellPtr
    ld a, [hl]
    pop hl
    swap a
    and 7
    dec a
    add a, FL_T_HINT
    ld e, 1
    jr .put
.player:
    and a
    jr nz, .marked
    ld a, FL_T_CELL
    ld e, 0
    jr .put
.marked:
    cp 2
    jr nz, .sat
    ld a, FL_T_SKY
    ld e, 0
    jr .put
.sat:
    ; neighbours: right 1, down 2, left 4, up 8
    ld d, 0
    push hl
    inc hl
    call FlSatAt
    jr z, .r
    set 0, d
.r:
    ld a, l
    add a, FL_W - 1
    ld l, a
    jr nc, .r1
    inc h
.r1:
    call FlSatAt                ; down
    jr z, .dn
    set 1, d
.dn:
    pop hl
    push hl
    dec hl
    call FlSatAt                ; left
    jr z, .lf
    set 2, d
.lf:
    ld a, l
    sub FL_W - 1
    ld l, a
    jr nc, .l1
    dec h
.l1:
    call FlSatAt                ; up
    jr z, .up
    set 3, d
.up:
    pop hl
    ; red when a corner touches another satellite
    ld e, 0
    push hl
    ld a, l
    sub FL_W + 1
    ld l, a
    jr nc, .d1
    dec h
.d1:
    call FlSatAt                ; up-left
    jr nz, .red
    inc hl
    inc hl
    call FlSatAt                ; up-right
    jr nz, .red
    ld a, l
    add a, FL_W * 2
    ld l, a
    jr nc, .d2
    inc h
.d2:
    call FlSatAt                ; down-right
    jr nz, .red
    dec hl
    dec hl
    call FlSatAt                ; down-left
    jr z, .ok
.red:
    ld e, 6
.ok:
    pop hl
    ld a, d
    add a, FL_T_SAT
.put:
    push af
    ld a, b
    add a, FL_GX
    ld b, a
    ld a, c
    add a, FL_GY
    ld c, a
    pop af
    jp PutTile

; Row and column counts: white, dim when full, red when over.
FlDrawCounts:
    ld c, 0
.rows:
    ; marked satellites in row C
    ld b, 0
    ld d, 0
.rc:
    push bc
    call FlMarkPtr
    call FlSatAt
    pop bc
    add a, d
    ld d, a
    inc b
    ld a, [wFlN]
    cp b
    jr nz, .rc
    ld hl, wFlSky + FL_ROWS
    ld a, l
    add a, c
    ld l, a
    jr nc, .h
    inc h
.h:
    ld a, [hl]
    ld e, a                     ; the count
    call FlCountPal
    ld a, [wFlN]
    add a, FL_GX
    ld b, a
    push bc
    ld a, c
    add a, FL_GY
    ld c, a
    ld a, e
    add a, "0" - 32
    ld e, d
    call PutTile
    pop bc
    inc c
    ld a, [wFlN]
    cp c
    jr nz, .rows
    ; columns
    ld b, 0
.cols:
    ld c, 0
    ld d, 0
.cc:
    push bc
    call FlMarkPtr
    call FlSatAt
    pop bc
    add a, d
    ld d, a
    inc c
    ld a, [wFlN]
    cp c
    jr nz, .cc
    ld hl, wFlSky + FL_COLS
    ld a, l
    add a, b
    ld l, a
    jr nc, .h2
    inc h
.h2:
    ld a, [hl]
    ld e, a
    call FlCountPal
    push bc
    ld a, b
    add a, FL_GX
    ld b, a
    ld c, FL_GY - 1
    ld a, e
    add a, "0" - 32
    ld e, d
    call PutTile
    pop bc
    inc b
    ld a, [wFlN]
    cp b
    jr nz, .cols
    ret

; D = marked, E = wanted: D = the attribute for the count (E kept).
FlCountPal:
    ld a, d
    cp e
    ld d, $08 | 2
    ret c
    ld d, $08 | 3
    ret z
    ld d, $08 | 5
    ret

; The fleet panel: for each length, the ship and found/wanted.
FlDrawFleet:
    call FlCountShips
    ld a, 4
.each:
    push af
    call FlFleetLine
    pop af
    dec a
    jr nz, .each
    ret

; Line for ships of length A (rows 5, 7, 9, 11 for 4, 3, 2, 1).
FlFleetLine:
    ld [wFlT], a
    ld b, a
    ld a, 4
    sub b
    add a, a
    add a, 5
    ld c, a                     ; row
    ld [wFlT + 1], a
    ; wanted
    ld hl, FlFleet8
    ld a, [wFlN]
    cp 8
    jr z, .f
    ld hl, FlFleet10
.f:
    ld a, 4
    sub b
    add a, l
    ld l, a
    jr nc, .f1
    inc h
.f1:
    ld a, [hl]
    ld [wFlT + 2], a            ; wanted
    ld hl, wFlFound
    ld a, l
    add a, b
    ld l, a
    jr nc, .f2
    inc h
.f2:
    ld a, [hl]
    ld [wFlT + 3], a            ; found
    ld hl, wFlT + 2
    cp [hl]
    ld e, 0
    jr nz, .pal
    ld e, 1
.pal:
    ; clear the ship's columns, then draw it
    ld b, 13
.clr:
    xor a
    push de
    ld e, $08 | 2
    call PutTile
    pop de
    inc b
    ld a, b
    cp 17
    jr nz, .clr
    ld a, [wFlT + 2]
    and a
    jr nz, .show
    ld a, 2                     ; none of this length: a blank line
    ld b, 17
    ld de, TxtFlBlank + 17
    jp FlText
.show:
    ld b, 13
    ld a, [wFlT]
    cp 1
    jr nz, .long
    ld a, FL_T_SAT
    call PutTile
    jr .num
.long:
    ld a, FL_T_SAT + 1          ; the left end joins right
    call PutTile
    inc b
    ld a, [wFlT]
    sub 2
    jr z, .end
.mid:
    push af
    ld a, FL_T_SAT + 5          ; a middle joins both ways
    call PutTile
    pop af
    inc b
    dec a
    jr nz, .mid
.end:
    ld a, FL_T_SAT + 4
    call PutTile
.num:
    ld hl, wFlBuf
    ld a, [wFlT + 3]
    cp 10
    jr c, .n
    ld a, 9
.n:
    add a, "0"
    ld [hl+], a
    ld a, "/"
    ld [hl+], a
    ld a, [wFlT + 2]
    add a, "0"
    ld [hl+], a
    xor a
    ld [hl], a
    ld a, e
    and a
    ld a, 2
    jr z, .t
    ld a, 4
.t:
    ld b, 17
    ld de, wFlBuf
    ld hl, wFlT + 1
    ld c, [hl]
    jp FlText

; Count the complete ships marked: straight runs with nothing joined at
; their sides, by length (into wFlFound 1-4).
FlCountShips:
    ld hl, wFlFound
    ld bc, 5
    xor a
    call MemFill
    ld hl, wFlMark + FL_W + 1
    ld c, 0
.row:
    ld b, 0
.col:
    push bc
    push hl
    call FlSatAt
    jr z, .no
    ; a ship starts here: nothing marked to the left or above
    dec hl
    call FlSatAt
    inc hl
    jr nz, .no
    push hl
    ld a, l
    sub FL_W
    ld l, a
    jr nc, .u
    dec h
.u:
    call FlSatAt
    pop hl
    jr nz, .no
    ; run across
    ld d, 0
    push hl
.across:
    call FlSatAt
    jr z, .ae
    inc d
    inc hl
    jr .across
.ae:
    pop hl
    ld e, 0
    push hl
.down:
    call FlSatAt
    jr z, .de
    inc e
    ld a, l
    add a, FL_W
    ld l, a
    jr nc, .down
    inc h
    jr .down
.de:
    pop hl
    ; both ways longer than 1: not a straight ship
    ld a, d
    cp 2
    jr c, .len
    ld a, e
    cp 2
    jr nc, .no
.len:
    ld a, d
    cp e
    jr nc, .big
    ld a, e
.big:
    cp 5
    jr nc, .no
    ; nothing joined at the sides (corners count as joined too)
    ld [wFlT + 4], a
    push bc
    push de
    push hl
    call FlShipAlone
    pop hl
    pop de
    pop bc
    jr nz, .no
    call FlRunHints
    jr nz, .no
    ld a, [wFlT + 4]
    ld e, a
    ld d, 0
    ld hl, wFlFound
    add hl, de
    inc [hl]
.no:
    pop hl
    pop bc
    inc hl
    inc b
    ld a, b
    cp 10
    jr nz, .col
    inc hl
    inc hl
    inc c
    ld a, c
    cp 10
    jr nz, .row
    ret

; Z if every revealed cell in the ship (length wFlT+4, starting at HL,
; across if D > 1) shows the piece the ship has there. B, C = its column, row.
FlRunHints:
    ld a, d
    cp 2
    ld a, 0
    jr c, .down
    inc a
.down:
    ld [wFlT + 5], a            ; 1 across
    ld e, 0                     ; position in the run
.cell:
    ld a, [hl]
    bit 7, a
    jr z, .next
    ; the piece wanted at position E
    ld a, [wFlT + 4]
    cp 1
    ld d, 1                     ; single
    jr z, .want
    ld a, e
    and a
    jr nz, .notfirst
    ld a, [wFlT + 5]
    and a
    ld d, 2                     ; end, the rest to the right
    jr nz, .want
    ld d, 3                     ; end, the rest below
    jr .want
.notfirst:
    ld a, [wFlT + 4]
    dec a
    cp e
    ld d, 6                     ; middle
    jr nz, .want
    ld a, [wFlT + 5]
    and a
    ld d, 4                     ; end, the rest to the left
    jr nz, .want
    ld d, 5                     ; end, the rest above
.want:
    push hl
    push bc
    push de
    call FlCellPtr
    ld a, [hl]
    pop de
    pop bc
    pop hl
    swap a
    and 7
    dec a
    cp d
    ret nz
.next:
    ; on to the next cell of the run
    ld a, [wFlT + 5]
    and a
    jr z, .dn
    inc hl
    inc b
    jr .step
.dn:
    ld a, l
    add a, FL_W
    ld l, a
    jr nc, .d1
    inc h
.d1:
    inc c
.step:
    inc e
    ld a, [wFlT + 4]
    cp e
    jr nz, .cell
    xor a
    ret

; Z if the ship of length wFlT+4 starting at HL (across if D > 1, else down)
; has no other satellite in the ring of cells round it.
FlShipAlone:
    ld a, [wFlT + 4]
    ld b, a                     ; length
    ld a, d
    cp 2
    ld c, 1                     ; step
    jr nc, .step
    ld c, FL_W
.step:
    ; the ring = every neighbour of every cell that is not itself in the ship
    ; Simplest: count satellites in the ship's box grown by one, which must
    ; be exactly its length.
    ld a, l
    sub FL_W + 1
    ld l, a
    jr nc, .t
    dec h
.t:
    ; box: (length + 2) by 3 across, or 3 by (length + 2) down
    ld d, 0                     ; satellites seen
    ld a, c
    cp 1
    jr nz, .tall
    ld e, 3                     ; rows
.r1:
    push hl
    ld a, b
    add a, 2
.c1:
    push af
    call FlSatAt
    add a, d
    ld d, a
    pop af
    inc hl
    dec a
    jr nz, .c1
    pop hl
    ld a, l
    add a, FL_W
    ld l, a
    jr nc, .n1
    inc h
.n1:
    dec e
    jr nz, .r1
    jr .cmp
.tall:
    ld a, b
    add a, 2
    ld e, a                     ; rows
.r2:
    push hl
    ld a, 3
.c2:
    push af
    call FlSatAt
    add a, d
    ld d, a
    pop af
    inc hl
    dec a
    jr nz, .c2
    pop hl
    ld a, l
    add a, FL_W
    ld l, a
    jr nc, .n2
    inc h
.n2:
    dec e
    jr nz, .r2
.cmp:
    ld a, d
    cp b
    ret

; ---------------------------------------------------------------- playing
FlCursor:
    ld a, [wFlDone]
    and a
    jr nz, .hide
    ld a, [wFlPause]
    and a
    jr nz, .hide
    ld a, [wFlCY]
    add a, FL_GY
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [wFlCX]
    add a, FL_GX
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, 2
    ld d, FL_T_CUR
    jp Corners
.hide:
    ld hl, ShadowOAM
    jp HideFrom

FlBoardUpdate:
    ld a, [wFlDone]
    and a
    jp nz, FlDoneUpdate
    ld a, [wFlPause]
    and a
    jp nz, FlPauseUpdate
    ld hl, wFlFrames
    inc [hl]
    ld a, [hl]
    cp 60
    jr c, .keys
    xor a
    ld [hl], a
    ld hl, wFlSecs
    call SecsTick
    call FlDrawTime
.keys:
    ld a, [wJoyPressed]
    bit 3, a
    jp nz, FlPauseOpen
    ; letting go of A and B ends a paint stroke
    ld a, [wJoyHeld]
    and PAD_A | PAD_B
    jr nz, .held
    xor a
    ld [wFlPaint], a
.held:
    ld a, [wJoyRep]
    and $F0
    jr z, .ab
    ld b, a
    ld a, [wFlN]
    ld c, a
    ld a, [wFlCX]
    bit 4, b
    jr z, .ml
    inc a
.ml:
    bit 5, b
    jr z, .mx
    dec a
.mx:
    call FlWrap
    ld [wFlCX], a
    ld a, [wFlCY]
    bit 7, b
    jr z, .mu
    inc a
.mu:
    bit 6, b
    jr z, .my
    dec a
.my:
    call FlWrap
    ld [wFlCY], a
    ld a, [wFlPaint]
    and a
    jr z, .moved
    call FlApply
    jr .changed
.moved:
    ld hl, SfxMove
    call SfxPlay
    jp FlCursor
.ab:
    ld a, [wJoyPressed]
    and PAD_A | PAD_B
    jp z, FlCursor
    ld b, a
    call FlCurMark
    bit 7, [hl]
    jr z, .free
    ld hl, SfxNope
    call SfxPlay
    jp FlCursor
.free:
    ld a, [hl]
    bit 0, b
    jr z, .bkey
    cp 1
    ld a, 2                     ; on a satellite: clear satellites
    jr z, .start
    ld a, 1                     ; else: mark satellites
    jr .start
.bkey:
    cp 2
    ld a, 4
    jr z, .start
    ld a, 3
.start:
    ld [wFlPaint], a
    call FlApply
.changed:
    call FlDrawAll
    call FlIsDone
    jp z, FlSolved
    jp FlCursor

; A (0-n wrapped) within 0..C-1.
FlWrap:
    bit 7, a
    jr z, .hi
    ld a, c
    dec a
    ret
.hi:
    cp c
    ret c
    xor a
    ret

; HL = the mark under the cursor.
FlCurMark:
    push bc
    ld a, [wFlCX]
    ld b, a
    ld a, [wFlCY]
    ld c, a
    call FlMarkPtr
    pop bc
    ret

; Paint the cell under the cursor in the stroke's way.
FlApply:
    call FlCurMark
    ld a, [hl]
    bit 7, a
    ret nz
    ld b, a
    ld a, [wFlPaint]
    cp 1
    jr nz, .p2
    ld a, b                     ; mark a satellite over unknown or sky
    cp 1
    ret z
    ld [hl], 1
    ld hl, SfxFill
    jp SfxPlay
.p2:
    cp 2
    jr nz, .p3
    ld a, b                     ; clear satellites only
    cp 1
    ret nz
    ld [hl], 0
    ld hl, SfxErase
    jp SfxPlay
.p3:
    cp 3
    jr nz, .p4
    ld a, b                     ; sky over unknown only
    and a
    ret nz
    ld [hl], 2
    ld hl, SfxCross
    jp SfxPlay
.p4:
    ld a, b                     ; clear sky only
    cp 2
    ret nz
    ld [hl], 0
    ld hl, SfxErase
    jp SfxPlay

; Z when the satellites marked are exactly the answer.
FlIsDone:
    ld c, 0
.row:
    ld b, 0
.col:
    call FlMarkPtr
    call FlSatAt
    ld d, a
    push de
    call FlCellPtr
    pop de
    ld a, [hl]
    and 1
    cp d
    ret nz
    inc b
    ld a, [wFlN]
    cp b
    jr nz, .col
    inc c
    cp c
    jr nz, .row
    xor a
    ret

; ---------------------------------------------------------------- solved
FlSolved:
    ld a, 1
    ld [wFlDone], a
    ld a, $FF
    ld [wFlResPuz], a
    ld a, [wFlPuz]
    call FlSolvedBit
    ld a, [hl]
    or b
    ld [hl], a
    ld a, [wFlPuz]
    call FlBestPtr
    ld de, wFlSecs
    push hl
    call BetterTime
    pop hl
    jr nc, .nb
    ld a, [wFlSecs]
    ld [hl+], a
    ld a, [wFlSecs + 1]
    ld [hl], a
    ld a, 1
    ld [wFlNewBest], a
.nb:
    call SaveGame
    ld hl, SfxSolved
    call SfxPlay
    ld a, 4
    ld bc, 0 * 256 + 16
    ld de, TxtFlDone1
    call FlText
    ld a, 2
    ld bc, 0 * 256 + 17
    ld de, TxtFlDone2
    call FlText
    ld a, [wFlSecs]
    ld l, a
    ld a, [wFlSecs + 1]
    ld h, a
    ld a, $08 | 4
    ld [wTextAttr], a
    ld bc, 14 * 256 + 16
    call PutTime
    ld a, [wFlNewBest]
    and a
    jp z, FlCursor
    ld a, 4
    ld bc, 15 * 256 + 17
    ld de, TxtFlNewBest
    call FlText
    jp FlCursor

FlDoneUpdate:
    call ShiftDoneKeys
    ret nz
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wFlSel]
    inc a
    ld hl, wFlCount
    cp [hl]
    jr nc, .list
    ld [wFlSel], a
    ld a, [wFlPuz]
    inc a
    ld [wFlPuz], a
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
    ld [wFlMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

; ---------------------------------------------------------------- pause
FlPauseOpen:
    ld a, 1
    ld [wFlPause], a
    ld a, 4
    ld bc, 0 * 256 + 16
    ld de, TxtFlPause1
    call FlText
    ld a, 2
    ld bc, 0 * 256 + 17
    ld de, TxtFlPause2
    call FlText
    ld hl, SfxPause
    call SfxPlay
    jp FlCursor

FlPauseUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .sel
    xor a
    ld [wFlPause], a
    call FlHelp
    jp FlCursor
.sel:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .b
    call FlReset
    call FlDrawAll
    call FlDrawTime
    xor a
    ld [wFlPause], a
    call FlHelp
    ld hl, SfxErase
    call SfxPlay
    jp FlCursor
.b:
    and PAD_B
    ret z
    xor a
    ld [wFlMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay
