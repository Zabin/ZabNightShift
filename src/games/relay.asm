; relay.asm - Relay Net: link the towers so each has the links it shows,
; with links straight across or down, one or two side by side, never
; crossing, and every tower in one network.
;
; List (wRnMode 0): the pack's networks; Select the next pack, A opens, B menu.
; Board (wRnMode 1): the d-pad moves the cursor; on a tower, hold A and press
; a direction to add a link that way (none, one, two, none again); hold B
; and press a direction to take the links away. Start pauses. A tower turns
; dim when it has its links and red when it has too many.
; Quitting keeps the board: opening it again carries on.

    jp RnEnter
    jp RnUpdate
    jp RnStatus

DEF RN_SCORE EQU wScores2 + 192 ; found bits (6 bytes), then best time per network (2 each)
DEF RN_BEST  EQU RN_SCORE + 6
DEF RN_GX    EQU 1
DEF RN_GY    EQU 3

SECTION "Relay RAM", WRAM0[$D000]
wRnCell:: ds 64                 ; 0 empty, $80 | n a tower, $10 | k links across, $20 | k down
wRnNet:: ds 64                  ; the network's record (see RnData)
wRnSeen:: ds 64
wRnStack:: ds 80
wRnInit:: ds 1
wRnMode:: ds 1
wRnPack:: ds 1
wRnSel:: ds 1
wRnPuz:: ds 1
wRnFirst:: ds 1
wRnCount:: ds 1
wRnW:: ds 1
wRnH:: ds 1
wRnName:: ds 2
wRnCX:: ds 1
wRnCY:: ds 1
wRnDone:: ds 1
wRnPause:: ds 1
wRnFrames:: ds 1
wRnSecs:: ds 2
wRnNewBest:: ds 1
wRnResPuz:: ds 1
wRnT:: ds 8
wRnBuf:: ds 24

SECTION "Relay code", ROMX, BANK[RELAY_BANK]

; ---------------------------------------------------------------- status
RnStatus:
    call RnSolvedCount
    ld c, a
    ld hl, wStatusBuf
    ld de, TxtRnFound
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
    ld de, TxtRnOf
.c2:
    ld a, [de]
    ld [hl+], a
    inc de
    and a
    jr nz, .c2
    ret

RnSolvedCount:
    ld hl, RN_SCORE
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
RnSolvedBit:
    ld c, a
    srl a
    srl a
    srl a
    ld e, a
    ld d, 0
    ld hl, RN_SCORE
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

RnIsSolved:
    call RnSolvedBit
    ld a, [hl]
    and b
    ret

RnBestPtr:
    ld l, a
    ld h, 0
    add hl, hl
    ld de, RN_BEST
    add hl, de
    ret

; ---------------------------------------------------------------- entering
RnEnter:
    ld hl, $8000
    ld de, RnTiles
    ld bc, RnTilesEnd - RnTiles
    call LoadTiles
    ld de, RnPals
    xor a
    ld b, 8
    call SetPals
    ld de, RnObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, [wRnInit]
    and a
    jr nz, .go
    inc a
    ld [wRnInit], a
    ld a, $FF
    ld [wRnResPuz], a
    call ShiftPuz               ; a Full Shift: straight to its task
    jr nc, .go
    ld [wRnPuz], a
    ld [wRnSel], a
    ld a, 1
    ld [wRnMode], a
.go:
    call RnPackInfo
    ld a, [wRnMode]
    and a
    jp nz, RnBoardEnter
    jp RnListEnter

RnUpdate:
    ld a, [wRnMode]
    and a
    jp z, RnListUpdate
    jp RnBoardUpdate

RnPackInfo:
    ld a, [wRnPack]
    ld l, a
    add a, a
    add a, a
    add a, l
    ld e, a
    ld d, 0
    ld hl, RnPacks
    add hl, de
    ld a, [hl+]
    ld [wRnFirst], a
    ld a, [hl+]
    ld [wRnCount], a
    inc hl                      ; (the size comes with each sky)
    ld a, [hl+]
    ld [wRnName], a
    ld a, [hl]
    ld [wRnName + 1], a
    ret

; Text DE at column B, row C in palette A (A kept).
RnText:
    or $08
    ld [wTextAttr], a
    push af
    call PutText
    pop af
    ret

; ---------------------------------------------------------------- the list
RnListEnter:
    ld hl, ShadowOAM
    call HideFrom
    ld a, 4
    ld bc, 1 * 256 + 1
    ld de, TxtRnTitle
    call RnText
    ld a, 2
    ld bc, 0 * 256 + 17
    ld de, TxtRnListFoot
    call RnText
    jp RnListDraw

RnListDraw:
    ld a, $08 | 2
    ld [wTextAttr], a
    xor a
    ld bc, 0 * 256 + 3
    ld de, 20 * 256 + 13
    call FillBox
    ld a, [wRnName]
    ld e, a
    ld a, [wRnName + 1]
    ld d, a
    ld a, 2
    ld bc, 1 * 256 + 3
    call RnText
    call RnStatus
    ld a, 3
    ld bc, 1 * 256 + 13
    ld de, wStatusBuf
    call RnText
    xor a
.each:
    push af
    call RnListItem
    pop af
    inc a
    ld hl, wRnCount
    cp [hl]
    jr c, .each
    jp RnListBest

RnListItem:
    ld [wRnT], a
    and 3
    add a, a
    add a, a
    add a, 3
    ld [wRnT + 1], a
    ld a, [wRnT]
    srl a
    srl a
    add a, a
    add a, 5
    ld [wRnT + 2], a
    ld a, [wRnT]
    inc a
    ld hl, wRnBuf
    call Dec2Text
    ld a, [wRnFirst]
    ld b, a
    ld a, [wRnT]
    add a, b
    call RnIsSolved
    ld a, 3
    jr z, .p
    ld a, 4
.p:
    push af
    ld a, [wRnT + 1]
    ld b, a
    ld a, [wRnT + 2]
    ld c, a
    pop af
    ld de, wRnBuf
    call RnText
    ld a, [wRnT + 1]
    dec a
    ld b, a
    ld a, [wRnT + 2]
    ld c, a
    ld a, [wRnSel]
    ld hl, wRnT
    cp [hl]
    ld a, "@" - 32
    jr z, .put
    xor a
.put:
    ld e, $08 | 4
    jp PutTile

RnListBest:
    ld a, [wRnFirst]
    ld b, a
    ld a, [wRnSel]
    add a, b
    call RnBestPtr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    or h
    jr nz, .time
    ld a, 2
    ld bc, 1 * 256 + 15
    ld de, TxtRnNotYet
    call RnText
    ld bc, 11 * 256 + 15
    ld de, TxtRnBlank + 11
    jp RnText
.time:
    push hl
    ld a, 2
    ld bc, 1 * 256 + 15
    ld de, TxtRnBest
    call RnText
    ld a, " " - 32
    ld e, $08 | 2
    call PutTile
    ld a, $08 | 4
    ld [wTextAttr], a
    pop hl
    ld bc, 6 * 256 + 15
    jp PutTime

RnListUpdate:
    ld a, [wJoyRep]
    and $F0
    jr z, .keys
    ld b, a
    ld a, [wRnSel]
    ld [wRnT + 3], a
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
    ld hl, wRnCount
    cp [hl]
    jr nc, .keys
    ld [wRnSel], a
    ld a, [wRnT + 3]
    call RnListItem
    ld a, [wRnSel]
    call RnListItem
    call RnListBest
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .a
    ld a, [wRnPack]
    inc a
    cp RN_PACKS
    jr c, .pk
    xor a
.pk:
    ld [wRnPack], a
    xor a
    ld [wRnSel], a
    call RnPackInfo
    call RnListDraw
    ld hl, SfxMove
    jp SfxPlay
.a:
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wRnFirst]
    ld b, a
    ld a, [wRnSel]
    add a, b
    ld [wRnPuz], a
    ld a, 1
    ld [wRnMode], a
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
RnBoardEnter:
    ld a, [wRnResPuz]
    ld b, a
    ld a, [wRnPuz]
    cp b
    jr z, .kept
    ld [wRnResPuz], a
    call RnLoad
.kept:
    ld a, [wRnNet]
    ld [wRnW], a
    ld a, [wRnNet + 1]
    ld [wRnH], a
    xor a
    ld [wRnDone], a
    ld [wRnPause], a
    ld [wRnNewBest], a
    ld a, 4
    ld bc, 1 * 256 + 1
    ld de, TxtRnTitle
    call RnText
    ld a, 3
    ld bc, 1 * 256 + 2
    ld de, TxtRnNet
    call RnText
    ld a, [wRnSel]
    inc a
    ld hl, wRnBuf
    call Dec2Text
    ld a, 2
    ld bc, 5 * 256 + 2
    ld de, wRnBuf
    call RnText
    ld a, 3
    ld bc, 10 * 256 + 2
    ld de, TxtRnBest
    call RnText
    ld a, [wRnPuz]
    call RnBestPtr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    or h
    jr nz, .bt
    ld a, 3
    ld bc, 15 * 256 + 2
    ld de, TxtRnNone
    call RnText
    jr .help
.bt:
    ld a, $08 | 4
    ld [wTextAttr], a
    ld bc, 15 * 256 + 2
    call PutTime
.help:
    call RnHelp
    call RnDrawAll
    call RnDrawTime
    jp RnCursor

; Bring in network wRnPuz: its record, then the towers on the grid.
RnLoad:
    ld a, [wRnPuz]
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                  ; * 64
    ld de, RnData
    add hl, de
    ld d, h
    ld e, l
    ld hl, wRnNet
    ld bc, 64
    call MemCopy
RnReset:
    ld hl, wRnCell
    ld bc, 64
    xor a
    call MemFill
    ld a, [wRnNet]
    ld [wRnW], a
    ld a, [wRnNet + 1]
    ld [wRnH], a
    ld hl, wRnNet + 3
    ld a, [wRnNet + 2]
.tower:
    push af
    ld a, [hl+]                 ; row
    ld c, a
    ld a, [hl+]                 ; column
    ld b, a
    ld a, [hl+]                 ; links wanted
    or $80
    push hl
    push af
    call RnCellPtr
    pop af
    ld [hl], a
    pop hl
    pop af
    dec a
    jr nz, .tower
    xor a
    ld [wRnSecs], a
    ld [wRnSecs + 1], a
    ld [wRnFrames], a
    ; the cursor starts on the first tower
    ld a, [wRnNet + 3]
    ld [wRnCY], a
    ld a, [wRnNet + 4]
    ld [wRnCX], a
    ret

; HL = the cell at column B, row C. Keeps BC, DE.
RnCellPtr:
    push de
    ld a, [wRnW]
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
    ld de, wRnCell
    add hl, de
    pop de
    ret

RnHelp:
    ld a, 2
    ld bc, 0 * 256 + 0
    ld de, TxtRnBlank
    call RnText
    ld a, 3
    ld bc, 0 * 256 + 17
    ld de, TxtRnKeys
    jp RnText

RnDrawTime:
    ld a, $08 | 2
    ld [wTextAttr], a
    ld a, [wRnSecs]
    ld l, a
    ld a, [wRnSecs + 1]
    ld h, a
    ld bc, 15 * 256 + 1
    jp PutTime

; ---------------------------------------------------------------- drawing
RnDrawAll:
    ld c, 0
.row:
    ld b, 0
.col:
    push bc
    call RnDrawCell
    pop bc
    inc b
    ld a, [wRnW]
    cp b
    jr nz, .col
    inc c
    ld a, [wRnH]
    cp c
    jr nz, .row
    ret

; Draw the cell at column B, row C (2x2 tiles).
RnDrawCell:
    call RnCellPtr
    ld a, [hl]
    bit 7, a
    jr z, .notower
    and $0F
    ld [wRnT], a                ; links wanted
    call RnDegree               ; A = links it has
    ld e, 1
    ld hl, wRnT
    cp [hl]
    jr c, .pal
    ld e, 6
    jr z, .pal
    ld e, 7
.pal:
    ld a, [wRnT]
    dec a
    add a, a
    add a, a
    add a, RN_T_TOWER
    jr .put
.notower:
    ld e, 0
    and a
    ld a, RN_T_EMPTY
    jr z, .put
    ld a, [hl]
    and $03                     ; 1 or 2 links
    dec a
    ld d, a
    ld a, [hl]
    and $20                     ; down
    ld a, d
    jr z, .h
    add a, 2
.h:
    add a, a
    add a, a
    add a, RN_T_LINK
.put:
    ld [wRnT + 1], a
    ld a, b
    add a, a
    add a, RN_GX
    ld b, a
    ld a, c
    add a, a
    add a, RN_GY
    ld c, a
    ld a, [wRnT + 1]
    call PutTile
    inc b
    ld a, [wRnT + 1]
    inc a
    call PutTile
    dec b
    inc c
    ld a, [wRnT + 1]
    add a, 2
    call PutTile
    inc b
    ld a, [wRnT + 1]
    add a, 3
    jp PutTile

; A = the links reaching the tower at column B, row C. Keeps BC.
RnDegree:
    ld d, 0
    ; right: a link across in the next cell
    ld a, [wRnW]
    dec a
    cp b
    jr z, .left
    inc b
    call RnCellPtr
    dec b
    ld a, [hl]
    call .across
.left:
    ld a, b
    and a
    jr z, .down
    dec b
    call RnCellPtr
    inc b
    ld a, [hl]
    call .across
.down:
    ld a, [wRnH]
    dec a
    cp c
    jr z, .up
    inc c
    call RnCellPtr
    dec c
    ld a, [hl]
    call .downs
.up:
    ld a, c
    and a
    jr z, .done
    dec c
    call RnCellPtr
    inc c
    ld a, [hl]
    call .downs
.done:
    ld a, d
    ret
.across:
    bit 7, a
    ret nz
    bit 4, a
    ret z
    and 3
    add a, d
    ld d, a
    ret
.downs:
    bit 7, a
    ret nz
    bit 5, a
    ret z
    and 3
    add a, d
    ld d, a
    ret

; ---------------------------------------------------------------- playing
RnCursor:
    ld a, [wRnDone]
    and a
    jr nz, .hide
    ld a, [wRnPause]
    and a
    jr nz, .hide
    ld a, [wRnCY]
    add a, a
    add a, RN_GY
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [wRnCX]
    add a, a
    add a, RN_GX
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, 10
    ld d, RN_T_CUR
    jp Corners
.hide:
    ld hl, ShadowOAM
    jp HideFrom

RnBoardUpdate:
    ld a, [wRnDone]
    and a
    jp nz, RnDoneUpdate
    ld a, [wRnPause]
    and a
    jp nz, RnPauseUpdate
    ld hl, wRnFrames
    inc [hl]
    ld a, [hl]
    cp 60
    jr c, .keys
    xor a
    ld [hl], a
    ld hl, wRnSecs
    call SecsTick
    call RnDrawTime
.keys:
    ld a, [wJoyPressed]
    bit 3, a
    jp nz, RnPauseOpen
    ; A or B held with a direction: link or cut that way
    ld a, [wJoyHeld]
    and PAD_A | PAD_B
    jr z, .move
    ld [wRnT + 2], a
    ld a, [wJoyPressed]
    and $F0
    jp z, RnCursor
    call RnLinkKey
    jp RnCursor
.move:
    ld a, [wJoyRep]
    and $F0
    jp z, RnCursor
    ld b, a
    ld a, [wRnW]
    ld c, a
    ld a, [wRnCX]
    bit 4, b
    jr z, .ml
    inc a
.ml:
    bit 5, b
    jr z, .mx
    dec a
.mx:
    call RnWrap
    ld [wRnCX], a
    ld a, [wRnH]
    ld c, a
    ld a, [wRnCY]
    bit 7, b
    jr z, .mu
    inc a
.mu:
    bit 6, b
    jr z, .my
    dec a
.my:
    call RnWrap
    ld [wRnCY], a
    ld hl, SfxMove
    call SfxPlay
    jp RnCursor

RnWrap:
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

; From the tower under the cursor, the direction in A (a pad bit): A held
; (wRnT+2 bit 0) adds a link (none, one, two, none ...), B takes them away.
RnLinkKey:
    ld [wRnT + 3], a
    ld a, [wRnCX]
    ld b, a
    ld a, [wRnCY]
    ld c, a
    call RnCellPtr
    bit 7, [hl]
    jp z, .nope
    ; walk to the next tower that way
    ld d, 0                     ; cells crossed
    ld e, 0                     ; links they hold (and $10 across / $20 down)
.walk:
    ld a, [wRnT + 3]
    bit 4, a
    jr z, .l
    inc b
    ld a, [wRnW]
    cp b
    jp z, .nope
    ld e, $10
    jr .at
.l:
    bit 5, a
    jr z, .u
    ld a, b
    and a
    jp z, .nope
    dec b
    ld e, $10
    jr .at
.u:
    bit 6, a
    jr z, .d
    ld a, c
    and a
    jp z, .nope
    dec c
    ld e, $20
    jr .at
.d:
    inc c
    ld a, [wRnH]
    cp c
    jp z, .nope
    ld e, $20
.at:
    call RnCellPtr
    ld a, [hl]
    bit 7, a
    jr nz, .tower
    and a
    jr z, .free
    and $30
    cp e
    jr nz, .nope                ; a link crosses this way
    ld a, [hl]
    and 3
    ld [wRnT + 4], a            ; the links already there
.free:
    inc d
    jr .walk
.tower:
    ld a, d
    and a
    jr z, .nope                 ; towers side by side
    ; the new count
    ld a, d
    cp 1
    ; (wRnT+4 holds the old count only if a cell had links)
    ld a, [wRnT + 2]
    bit 0, a
    jr z, .cut
    ; is there a link already? look at the first cell crossed
    push bc
    push de
    call .first
    pop de
    pop bc
    inc a
    cp 3
    jr c, .set
    xor a
    jr .set
.cut:
    xor a
.set:
    ld [wRnT + 5], a
    and a
    jr z, .clear
    or e
.clear:
    ld [wRnT + 6], a            ; the value for every cell crossed
    ; walk back, writing it
.back:
    ld a, [wRnT + 3]
    bit 4, a
    jr z, .bl
    dec b
    jr .bw
.bl:
    bit 5, a
    jr z, .bu
    inc b
    jr .bw
.bu:
    bit 6, a
    jr z, .bd
    inc c
    jr .bw
.bd:
    dec c
.bw:
    call RnCellPtr
    bit 7, [hl]
    jr nz, .written
    ld a, [wRnT + 6]
    ld [hl], a
    jr .back
.written:
    ld a, [wRnT + 5]
    and a
    ld hl, SfxErase
    jr z, .snd
    ld hl, SfxFill
.snd:
    call SfxPlay
    call RnDrawAll
    call RnIsDone
    jp z, RnSolved
    ret
.nope:
    ld hl, SfxNope
    jp SfxPlay
; A = the links in the cell next to the cursor's tower, that way.
.first:
    ld a, [wRnCX]
    ld b, a
    ld a, [wRnCY]
    ld c, a
    ld a, [wRnT + 3]
    bit 4, a
    jr z, .fl
    inc b
    jr .fg
.fl:
    bit 5, a
    jr z, .fu
    dec b
    jr .fg
.fu:
    bit 6, a
    jr z, .fd
    dec c
    jr .fg
.fd:
    inc c
.fg:
    call RnCellPtr
    ld a, [hl]
    and 3
    ret

; Z when every tower has its links and they all join up.
RnIsDone:
    ; every tower satisfied
    ld c, 0
.row:
    ld b, 0
.col:
    call RnCellPtr
    ld a, [hl]
    bit 7, a
    jr z, .next
    and $0F
    ld e, a
    push de
    call RnDegree
    pop de
    cp e
    ret nz
.next:
    inc b
    ld a, [wRnW]
    cp b
    jr nz, .col
    inc c
    ld a, [wRnH]
    cp c
    jr nz, .row
    ; one network: flood from the first tower along the links
    ld hl, wRnSeen
    ld bc, 64
    xor a
    call MemFill
    ld a, [wRnNet + 4]
    ld b, a
    ld a, [wRnNet + 3]
    ld c, a
    ld hl, wRnStack
    ld a, b
    ld [hl+], a
    ld a, c
    ld [hl+], a
    ld a, 1
    ld [wRnT + 7], a            ; towers reached
    push hl
    call RnSeenPtr
    ld [hl], 1
    pop hl
.pop:
    ld a, l
    cp LOW(wRnStack)
    jr nz, .take
    ld a, h
    cp HIGH(wRnStack)
    jr z, .flooded
.take:
    dec hl
    ld c, [hl]
    dec hl
    ld b, [hl]
    ; each way with a link: walk to the tower at the end
    ld a, PAD_RIGHT
    call .way
    ld a, PAD_LEFT
    call .way
    ld a, PAD_UP
    call .way
    ld a, PAD_DOWN
    call .way
    jr .pop
.flooded:
    ld a, [wRnNet + 2]
    ld b, a
    ld a, [wRnT + 7]
    cp b
    ret
; From the tower at B, C, the way A: push the tower at the end of a link.
.way:
    push bc
    ld [wRnT + 3], a
    ld e, $10
    and PAD_RIGHT | PAD_LEFT
    jr nz, .w
    ld e, $20
.w:
    ld a, [wRnT + 3]
    bit 4, a
    jr z, .wl
    inc b
    jr .wc
.wl:
    bit 5, a
    jr z, .wu
    dec b
    jr .wc
.wu:
    bit 6, a
    jr z, .wd
    dec c
    jr .wc
.wd:
    inc c
.wc:
    ; off the grid?
    ld a, b
    cp 16
    jr nc, .wno
    ld a, [wRnW]
    cp b
    jr z, .wno
    jr c, .wno
    ld a, c
    cp 16
    jr nc, .wno
    ld a, [wRnH]
    cp c
    jr z, .wno
    jr c, .wno
    push hl
    call RnCellPtr
    ld a, [hl]
    pop hl
    bit 7, a
    jr nz, .wtower
    and $30
    cp e
    jr nz, .wno
    jr .w
.wtower:
    ld a, [wRnT + 3]            ; only if we crossed a link to get here
    push hl
    call RnSeenPtr
    ld a, [hl]
    and a
    jr nz, .wseen
    ld [hl], 1
    pop hl
    ld a, b
    ld [hl+], a
    ld a, c
    ld [hl+], a
    ld a, [wRnT + 7]
    inc a
    ld [wRnT + 7], a
    pop bc
    ret
.wseen:
    pop hl
.wno:
    pop bc
    ret

; HL = the seen flag of column B, row C.
RnSeenPtr:
    push de
    call RnCellPtr
    ld de, wRnSeen - wRnCell
    add hl, de
    pop de
    ret

; ---------------------------------------------------------------- solved
RnSolved:
    ld a, 1
    ld [wRnDone], a
    ld a, $FF
    ld [wRnResPuz], a
    ld a, [wRnPuz]
    call RnSolvedBit
    ld a, [hl]
    or b
    ld [hl], a
    ld a, [wRnPuz]
    call RnBestPtr
    ld de, wRnSecs
    push hl
    call BetterTime
    pop hl
    jr nc, .nb
    ld a, [wRnSecs]
    ld [hl+], a
    ld a, [wRnSecs + 1]
    ld [hl], a
    ld a, 1
    ld [wRnNewBest], a
.nb:
    call SaveGame
    ld hl, SfxSolved
    call SfxPlay
    ld a, 4
    ld bc, 0 * 256 + 0
    ld de, TxtRnDone1
    call RnText
    ld a, 2
    ld bc, 0 * 256 + 17
    ld de, TxtRnDone2
    call RnText
    ld a, [wRnSecs]
    ld l, a
    ld a, [wRnSecs + 1]
    ld h, a
    ld a, $08 | 4
    ld [wTextAttr], a
    ld bc, 14 * 256 + 0
    call PutTime
    ld a, [wRnNewBest]
    and a
    jp z, RnCursor
    ld a, 4
    ld bc, 15 * 256 + 17
    ld de, TxtRnNewBest
    call RnText
    jp RnCursor

RnDoneUpdate:
    call ShiftDoneKeys
    ret nz
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wRnSel]
    inc a
    ld hl, wRnCount
    cp [hl]
    jr nc, .list
    ld [wRnSel], a
    ld a, [wRnPuz]
    inc a
    ld [wRnPuz], a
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
    ld [wRnMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

; ---------------------------------------------------------------- pause
RnPauseOpen:
    ld a, 1
    ld [wRnPause], a
    ld a, 4
    ld bc, 0 * 256 + 0
    ld de, TxtRnPause1
    call RnText
    ld a, 2
    ld bc, 0 * 256 + 17
    ld de, TxtRnPause2
    call RnText
    ld hl, SfxPause
    call SfxPlay
    jp RnCursor

RnPauseUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .sel
    xor a
    ld [wRnPause], a
    call RnHelp
    jp RnCursor
.sel:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .b
    call RnReset
    call RnDrawAll
    call RnDrawTime
    xor a
    ld [wRnPause], a
    call RnHelp
    ld hl, SfxErase
    call SfxPlay
    jp RnCursor
.b:
    and PAD_B
    ret z
    xor a
    ld [wRnMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay
