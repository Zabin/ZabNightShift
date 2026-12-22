; patience.asm - Night Patience: a solitaire of 8 columns, 4 spare racks and
; 4 suit stacks, played with the d-pad.
;
; Deal screen (wPtMode 0): pick a deal (1-32000, up/down 1, left/right 100,
; Select a random one), A deals, B goes back to the menu.
; Table (wPtMode 1): the cursor moves over the racks and suit stacks (top row)
; and the columns. A picks up the card (or the ordered run) under the cursor
; and A again puts it down; A twice on the same place sends the card to its
; suit stack, or to a free rack. B drops what is picked up; Select undoes a
; move (and the cards that went up by themselves after it). Start pauses.
; After every move, cards no other card can need go up to their stacks.
;
; Cards are 0-51: rank (0 ace .. 12 king) * 4 + suit (0 clubs, 1 diamonds,
; 2 hearts, 3 spades). Places: 0-7 the columns, 8-11 the racks, 12 the
; stacks. The deal is the well-known public shuffle, so deal numbers match
; other games of this kind (tools/patience.py makes the same deals).

    jp PtEnter
    jp PtUpdate
    jp PtStatus

DEF PT_SAVE EQU wScores2 + 352  ; won (2), played (2), best time (2), streak, best streak,
                                ; last deal (2), deals 1-48 won (6 bytes of bits)
DEF PT_HIST EQU 512             ; moves kept for undo (4 bytes each)
DEF PT_ROWS EQU 13              ; the most cards a column shows whole

SECTION "Patience RAM", WRAM0[$D000]
wPtCol:: ds 8 * 24              ; the columns, top card last
wPtLen:: ds 8
wPtCell:: ds 4                  ; $FF an empty rack
wPtFound:: ds 4                 ; cards on each suit's stack
wPtHist:: ds PT_HIST * 4        ; each move: from, to, count (| $80 went up by itself), first card
wPtHistN:: ds 2
wPtDeck:: ds 52
wPtSeed:: ds 4
wPtAcc:: ds 4
wPtMul:: ds 4
wPtDeal:: ds 2
wPtInit:: ds 1
wPtMode:: ds 1
wPtLive:: ds 1                  ; a deal is on the table
wPtCX:: ds 1
wPtCY:: ds 1                    ; 0 the racks and stacks, 1 the columns
wPtSel:: ds 1                   ; the place picked up from, $FF none
wPtDone:: ds 1
wPtPause:: ds 1
wPtMoved:: ds 1                 ; this deal has been played (counted)
wPtFrames:: ds 1
wPtSecs:: ds 2
wPtNewBest:: ds 1
wPtT:: ds 8
wPtNum:: ds 4
wPtBuf:: ds 24

SECTION "Patience code", ROMX, BANK[PATIENCE_BANK]

; ---------------------------------------------------------------- status
PtStatus:
    ld hl, wStatusBuf
    ld de, TxtPtWon
    call PtCopy
    ld d, h
    ld e, l
    ld a, [PT_SAVE]
    ld l, a
    ld a, [PT_SAVE + 1]
    ld h, a
    call PtNum16
    ld de, TxtPtOf
    call PtCopy
    ld d, h
    ld e, l
    ld a, [PT_SAVE + 2]
    ld l, a
    ld a, [PT_SAVE + 3]
    ld h, a
    call PtNum16
    xor a
    ld [hl], a
    ret

; Copy the text at DE to HL (without its 0); HL ends after it.
PtCopy:
    ld a, [de]
    and a
    ret z
    ld [hl+], a
    inc de
    jr PtCopy

; HL (0-65535) in decimal at DE, no leading zeros; HL ends after the digits
; (no 0 is written after them).
PtNum16:
    ld a, l
    ld [wPtNum], a
    ld a, h
    ld [wPtNum + 1], a
    ld h, d
    ld l, e
    ld de, .pows
    ld b, 0                     ; a digit has been written
.pow:
    ld a, [de]
    ld [wPtNum + 2], a
    inc de
    ld a, [de]
    ld [wPtNum + 3], a
    inc de
    ld c, a
    ld a, [wPtNum + 2]
    or c
    jr z, .units
    ld c, "0"
.sub:
    push hl
    ld a, [wPtNum]
    ld l, a
    ld a, [wPtNum + 2]
    ld h, a
    ld a, l
    sub h
    ld l, a
    ld a, [wPtNum + 3]
    ld h, a
    ld a, [wPtNum + 1]
    sbc a, h
    jr c, .done
    ld [wPtNum + 1], a
    ld a, l
    ld [wPtNum], a
    pop hl
    inc c
    jr .sub
.done:
    pop hl
    ld a, c
    cp "0"
    jr nz, .put
    ld a, b
    and a
    jr z, .pow
    ld a, c
.put:
    ld [hl+], a
    ld b, 1
    jr .pow
.units:
    ld a, [wPtNum]
    add a, "0"
    ld [hl+], a
    ret
.pows:
    dw 10000, 1000, 100, 10, 0

; ---------------------------------------------------------------- entering
PtEnter:
    ld hl, $8000
    ld de, PtTiles
    ld bc, PtTilesEnd - PtTiles
    call LoadTiles
    ld de, PtPals
    xor a
    ld b, 8
    call SetPals
    ld de, PtObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, [wPtInit]
    and a
    jr nz, .go
    inc a
    ld [wPtInit], a
    ; carry on from the deal after the last one played
    ld a, [PT_SAVE + 8]
    ld l, a
    ld a, [PT_SAVE + 9]
    ld h, a
    inc hl
    call PtClampDeal
.go:
    ld a, [wPtMode]
    and a
    jp nz, PtTableEnter
    jp PtListEnter

PtUpdate:
    ld a, [wPtMode]
    and a
    jp z, PtListUpdate
    jp PtTableUpdate

; wPtDeal = HL, wrapped into 1-32000.
PtClampDeal:
    bit 7, h
    jr nz, .low                 ; below 0: from the top
    ld a, h
    or l
    jr z, .low
    ld a, l
    sub LOW(32001)
    ld a, h
    sbc a, HIGH(32001)
    jr c, .ok
    ld hl, 1
    jr .ok
.low:
    ld hl, 32000
.ok:
    ld a, l
    ld [wPtDeal], a
    ld a, h
    ld [wPtDeal + 1], a
    ret

; Text DE at column B, row C in palette A (A kept).
PtText:
    or $08
    ld [wTextAttr], a
    push af
    call PutText
    pop af
    ret

; ---------------------------------------------------------------- the deal screen
PtListEnter:
    ld hl, ShadowOAM
    call HideFrom
    ld a, 7
    ld bc, 1 * 256 + 1
    ld de, TxtPtTitle
    call PtText
    ld a, 6
    ld bc, 1 * 256 + 3
    ld de, TxtPtDeal
    call PtText
    ld bc, 1 * 256 + 4
    ld de, TxtPtUpDown
    call PtText
    ld bc, 1 * 256 + 5
    ld de, TxtPtRandom
    call PtText
    ld bc, 1 * 256 + 11
    ld de, TxtPtHelp1
    call PtText
    ld bc, 1 * 256 + 12
    ld de, TxtPtHelp2
    call PtText
    ld bc, 1 * 256 + 13
    ld de, TxtPtHelp3
    call PtText
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtPtListFoot
    call PtText
    call PtListStats
    jp PtListNum

PtListNum:
    ld a, 5
    ld bc, 6 * 256 + 3
    ld de, TxtPtBlank + 14
    call PtText
    ld a, [wPtDeal]
    ld l, a
    ld a, [wPtDeal + 1]
    ld h, a
    ld de, wPtBuf
    call PtNum16
    xor a
    ld [hl], a
    ld a, 7
    ld bc, 6 * 256 + 3
    ld de, wPtBuf
    jp PtText

PtListStats:
    call PtStatus
    ld a, 5
    ld bc, 1 * 256 + 7
    ld de, wStatusBuf
    call PtText
    ld a, 6
    ld bc, 1 * 256 + 8
    ld de, TxtPtBest
    call PtText
    ld a, [PT_SAVE + 4]
    ld l, a
    ld a, [PT_SAVE + 5]
    ld h, a
    or l
    jr nz, .time
    ld a, 5
    ld bc, 11 * 256 + 8
    ld de, TxtPtNone
    call PtText
    jr .streak
.time:
    ld a, $08 | 5
    ld [wTextAttr], a
    ld bc, 11 * 256 + 8
    call PutTime
.streak:
    ld a, 6
    ld bc, 1 * 256 + 9
    ld de, TxtPtStreak
    call PtText
    ld a, [PT_SAVE + 6]
    ld hl, wPtBuf
    call DecText
    xor a
    ld [hl], a
    ld a, 5
    ld bc, 8 * 256 + 9
    ld de, wPtBuf
    call PtText
    ld a, 6
    ld bc, 12 * 256 + 9
    ld de, TxtPtBestStreak
    call PtText
    ld a, [PT_SAVE + 7]
    ld hl, wPtBuf
    call DecText
    xor a
    ld [hl], a
    ld a, 5
    ld bc, 17 * 256 + 9
    ld de, wPtBuf
    jp PtText

PtListUpdate:
    ld a, [wJoyRep]
    and $F0
    jr z, .keys
    ld b, a
    ld a, [wPtDeal]
    ld l, a
    ld a, [wPtDeal + 1]
    ld h, a
    ld de, 1
    bit 6, b
    jr nz, .add
    ld de, -1
    bit 7, b
    jr nz, .add
    ld de, 100
    bit 4, b
    jr nz, .add
    ld de, -100
.add:
    add hl, de
    call PtClampDeal
    call PtListNum
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .a
    ; a random deal: a number from 0 to 65535, less 32000 while it can, + 1
    call Rand
    ld h, a
    call Rand
    ld l, a
.rnd:
    ld a, l
    sub LOW(32000)
    ld e, a
    ld a, h
    sbc a, HIGH(32000)
    jr c, .rok
    ld h, a
    ld l, e
    jr .rnd
.rok:
    inc hl
    call PtClampDeal
    call PtListNum
    ld hl, SfxMove
    jp SfxPlay
.a:
    and PAD_A | PAD_START
    jr z, .b
    ld a, 1
    ld [wPtMode], a
    ld [wGameSwap], a
    xor a
    ld [wPtLive], a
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

; ---------------------------------------------------------------- dealing
; Deal wPtDeal: 52 cards round the 8 columns with the public shuffle.
PtDealCards:
    ; the seed is the deal number
    ld a, [wPtDeal]
    ld [wPtSeed], a
    ld a, [wPtDeal + 1]
    ld [wPtSeed + 1], a
    xor a
    ld [wPtSeed + 2], a
    ld [wPtSeed + 3], a
    ld hl, wPtDeck
    ld b, 52
    xor a
.deck:
    ld [hl+], a
    inc a
    dec b
    jr nz, .deck
    ld hl, wPtLen
    ld bc, 8
    xor a
    call MemFill
    ld a, $FF
    ld hl, wPtCell
    ld [hl+], a
    ld [hl+], a
    ld [hl+], a
    ld [hl], a
    xor a
    ld hl, wPtFound
    ld [hl+], a
    ld [hl+], a
    ld [hl+], a
    ld [hl], a
    ld [wPtHistN], a
    ld [wPtHistN + 1], a
    ld [wPtT + 6], a            ; the card being dealt (0-51)
.card:
    call PtNextSeed
    ; j = (seed >> 16) mod (52 - i)
    ld a, [wPtT + 6]
    ld b, a
    ld a, 52
    sub b
    ld [wPtT + 7], a            ; cards left in the deck
    ld a, [wPtSeed + 2]
    ld l, a
    ld a, [wPtSeed + 3]
    ld h, a
    ld a, [wPtT + 7]
    ld e, a
    call PtMod
    ; the card deck[j] goes to column i mod 8
    ld e, a
    ld d, 0
    ld hl, wPtDeck
    add hl, de
    push hl
    ld d, [hl]
    ld a, [wPtT + 6]
    and 7
    call PtPushCard
    pop hl
    ; deck[j] = deck[left - 1]
    ld a, [wPtT + 7]
    dec a
    ld e, a
    ld d, 0
    push hl
    ld hl, wPtDeck
    add hl, de
    ld a, [hl]
    pop hl
    ld [hl], a
    ld a, [wPtT + 6]
    inc a
    ld [wPtT + 6], a
    cp 52
    jr nz, .card
    ret

; seed = (seed * 214013 + 2531011) & $7FFFFFFF
PtNextSeed:
    ld hl, wPtAcc
    xor a
    ld [hl+], a
    ld [hl+], a
    ld [hl+], a
    ld [hl], a
    ld hl, wPtMul
    ld de, wPtSeed
    ld bc, 4
    call MemCopy
    ld hl, .mul
    ld c, 3
.byte:
    ld a, [hl+]
    push hl
    ld b, 8
.bit:
    srl a
    push af
    jr nc, .shift
    ; acc += mul
    ld hl, wPtAcc
    ld de, wPtMul
    and a
    push bc
    ld b, 4
.add:
    ld a, [de]
    adc a, [hl]
    ld [hl+], a
    inc de
    dec b
    jr nz, .add
    pop bc
.shift:
    ld hl, wPtMul
    sla [hl]
    inc hl
    rl [hl]
    inc hl
    rl [hl]
    inc hl
    rl [hl]
    pop af
    dec b
    jr nz, .bit
    pop hl
    dec c
    jr nz, .byte
    ; + 2531011, keep 31 bits
    ld hl, wPtAcc
    ld de, .inc
    and a
    ld b, 4
.add2:
    ld a, [de]
    adc a, [hl]
    ld [hl+], a
    inc de
    dec b
    jr nz, .add2
    ld a, [wPtAcc + 3]
    and $7F
    ld [wPtAcc + 3], a
    ld hl, wPtSeed
    ld de, wPtAcc
    ld bc, 4
    jp MemCopy
.mul:
    db $FD, $43, $03            ; 214013
.inc:
    db $C3, $9E, $26, $00       ; 2531011

; A = HL mod E (E 1-52).
PtMod:
    ld b, 16
    xor a
.l:
    add hl, hl
    rla
    cp e
    jr c, .n
    sub e
.n:
    dec b
    jr nz, .l
    ret

; ---------------------------------------------------------------- the cards
; HL = column A's cards. Keeps BC, DE.
PtColPtr:
    push de
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld d, h
    ld e, l
    add hl, hl
    add hl, de                  ; * 24
    ld de, wPtCol
    add hl, de
    pop de
    ret

; Put card D on top of column A.
PtPushCard:
    push af
    push de
    call PtColPtr
    pop de
    pop af
    push hl
    ld l, a
    ld h, 0
    ld bc, wPtLen
    add hl, bc
    ld a, [hl]
    inc [hl]
    pop hl
    add a, l
    ld l, a
    jr nc, .h
    inc h
.h:
    ld [hl], d
    ret

; A = column A's top card, or $FF when empty; HL points at it. Keeps BC, DE.
PtTop:
    push de
    ld e, a
    ld d, 0
    ld hl, wPtLen
    add hl, de
    ld a, [hl]
    and a
    jr z, .none
    push af
    ld a, e
    call PtColPtr
    pop af
    dec a
    add a, l
    ld l, a
    jr nc, .h
    inc h
.h:
    ld a, [hl]
    pop de
    ret
.none:
    pop de
    ld a, $FF
    ret

; Z if card E can go on card D (one rank lower, the other colour).
PtFits:
    push bc
    ld a, e
    srl a
    srl a
    inc a
    ld b, a
    ld a, d
    srl a
    srl a
    cp b
    jr nz, .out
    ld a, d
    and 3
    inc a
    and 2
    ld b, a
    ld a, e
    and 3
    inc a
    and 2
    xor b
    cp 2
.out:
    pop bc
    ret

; A = the length of the ordered run at the bottom of column A (0 if empty).
PtRunLen:
    ld c, a
    ld e, a
    ld d, 0
    ld hl, wPtLen
    add hl, de
    ld a, [hl]
    and a
    ret z
    ld b, a                     ; cards in the column
    ld a, c
    call PtTop                  ; HL = the top card
    ld c, 1
.l:
    ld a, c
    cp b
    jr nc, .out
    ld e, [hl]
    dec hl
    ld d, [hl]
    call PtFits
    jr nz, .out
    inc c
    jr .l
.out:
    ld a, c
    ret

; A = how many cards can move at once: (free racks + 1) * 2^(empty columns),
; not counting the target column when C is 1 (a move to an empty column).
PtLimit:
    ld hl, wPtCell
    ld b, 4
    ld d, 1
.cells:
    ld a, [hl+]
    cp $FF
    jr nz, .cn
    inc d
.cn:
    dec b
    jr nz, .cells
    ld hl, wPtLen
    ld b, 8
    ld e, 0
.cols:
    ld a, [hl+]
    and a
    jr nz, .en
    inc e
.en:
    dec b
    jr nz, .cols
    ld a, e
    sub c
    jr nc, .sh
    xor a
.sh:
    ld e, a
    ld a, d
.dbl:
    dec e
    bit 7, e
    ret nz
    add a, a
    cp 52
    jr c, .dbl
    ld a, 52
    ret

; Z if card D goes on its stack now (its stack has its rank - 1 cards).
PtUpOK:
    push hl
    push bc
    ld a, d
    and 3
    ld c, a
    ld b, 0
    ld hl, wPtFound
    add hl, bc
    ld a, d
    srl a
    srl a
    cp [hl]
    pop bc
    pop hl
    ret

; A = how many cards a move from place B to place C takes (0: not a move).
PtCount:
    ld a, b
    cp c
    jp z, .no
    cp 8
    jr c, .fromcol
    ; from a rack
    sub 8
    ld e, a
    ld d, 0
    ld hl, wPtCell
    add hl, de
    ld a, [hl]
    cp $FF
    jp z, .no
    ld d, a                     ; the card
    ld a, c
    cp 12
    jr nz, .r1
    call PtUpOK
    jp nz, .no
    jp .one
.r1:
    cp 8
    jp nc, .no                  ; rack to rack: no
    push de
    ld a, c
    call PtTop
    pop de
    cp $FF
    jp z, .one
    ld e, d
    ld d, a
    call PtFits
    jp nz, .no
    jp .one
.fromcol:
    push bc
    ld a, b
    call PtTop
    pop bc
    cp $FF
    jp z, .no
    ld d, a                     ; the top card
    ld a, c
    cp 12
    jr nz, .c1
    call PtUpOK
    jp nz, .no
    jp .one
.c1:
    cp 8
    jr c, .c2
    sub 8
    ld e, a
    push de
    ld d, 0
    ld hl, wPtCell
    add hl, de
    pop de
    ld a, [hl]
    cp $FF
    jp nz, .no
    jp .one
.c2:
    ; column to column: the run that fits
    push bc
    ld a, b
    call PtRunLen
    pop bc
    ld [wPtT], a                ; the run
    push bc
    ld a, c
    call PtTop
    pop bc
    cp $FF
    jr nz, .onto
    ; onto an empty column: as much of the run as can move
    push bc
    ld c, 1
    call PtLimit
    pop bc
    ld e, a
    ld a, [wPtT]
    cp e
    ret c
    ld a, e
    ret
.onto:
    ld [wPtT + 1], a            ; the target's top card
    push bc
    ld a, b
    call PtTop                  ; HL = the source's top card
    pop bc
    ld a, 1
    ld [wPtT + 2], a
.try:
    ld a, [wPtT + 1]
    ld d, a
    ld e, [hl]
    call PtFits
    jr z, .found
    dec hl
    ld a, [wPtT + 2]
    inc a
    ld [wPtT + 2], a
    ld e, a
    ld a, [wPtT]
    cp e
    jr nc, .try
    jr .no
.found:
    push bc
    ld c, 0
    call PtLimit
    pop bc
    ld e, a
    ld a, [wPtT + 2]
    cp e
    jr z, .ok
    jr nc, .no
.ok:
    ret
.one:
    ld a, 1
    ret
.no:
    xor a
    ret

; Move D cards from place B to place C, kept for undo with E ($80: went up
; by itself).
PtMove:
    ld a, d
    or e
    ld [wPtT + 3], a            ; the record's count
    ld a, d
    ld [wPtT + 4], a
    ld a, b
    ld [wPtT + 5], a
    ld a, c
    ld [wPtT + 6], a
    ld a, b
    cp 8
    jr c, .col
    ; from a rack
    sub 8
    ld e, a
    ld d, 0
    ld hl, wPtCell
    add hl, de
    ld a, [hl]
    ld [hl], $FF
    ld [wPtT + 7], a            ; the card
    call PtRecord
    ld a, [wPtT + 7]
    ld d, a
    jp PtPlaceOne
.col:
    ; from a column: the top D cards
    ld e, a
    ld d, 0
    ld hl, wPtLen
    add hl, de
    ld a, [wPtT + 4]
    ld d, a
    ld a, [hl]
    sub d
    ld [hl], a                  ; the column is shorter
    ld [wPtT + 1], a            ; where the moved cards start
    ld a, [wPtT + 5]
    call PtColPtr
    ld a, [wPtT + 1]
    add a, l
    ld l, a
    jr nc, .h
    inc h
.h:
    ld a, [hl]
    ld [wPtT + 7], a            ; the first card moved
    push hl
    call PtRecord
    pop hl
    ld a, [wPtT + 6]
    cp 8
    jr c, .tocol
    ld d, [hl]
    jp PtPlaceOne
.tocol:
    ; copy the run onto the target column
    push hl
    ld a, [wPtT + 6]
    call PtColPtr
    ld a, [wPtT + 6]
    ld e, a
    ld d, 0
    push hl
    ld hl, wPtLen
    add hl, de
    ld a, [hl]
    ld b, a
    ld a, [wPtT + 4]
    add a, [hl]
    ld [hl], a
    pop hl
    ld a, b
    add a, l
    ld l, a
    jr nc, .h2
    inc h
.h2:
    pop de
    ld a, [wPtT + 4]
    ld c, a
    ld b, 0
    jp MemCopy

; Card D goes to place wPtT+6 (a rack, the stacks, or a column).
PtPlaceOne:
    ld a, [wPtT + 6]
    cp 12
    jr nz, .r
    ld a, d
    and 3
    ld c, a
    ld b, 0
    ld hl, wPtFound
    add hl, bc
    inc [hl]
    ret
.r:
    cp 8
    jr c, .c
    sub 8
    ld c, a
    ld b, 0
    ld hl, wPtCell
    add hl, bc
    ld [hl], d
    ret
.c:
    jp PtPushCard

; Keep the move in wPtT+5 (from), +6 (to), +3 (count), +7 (card).
PtRecord:
    ld a, [wPtHistN]
    ld l, a
    ld a, [wPtHistN + 1]
    ld h, a
    ld a, h
    cp HIGH(PT_HIST)
    jr c, .room
    ; full: drop the oldest
    ld hl, wPtHist
    ld de, wPtHist + 4
    ld bc, PT_HIST * 4 - 4
.copy:
    ld a, [de]
    ld [hl+], a
    inc de
    dec bc
    ld a, b
    or c
    jr nz, .copy
    ld hl, PT_HIST - 1
.room:
    push hl
    add hl, hl
    add hl, hl
    ld de, wPtHist
    add hl, de
    ld a, [wPtT + 5]
    ld [hl+], a
    ld a, [wPtT + 6]
    ld [hl+], a
    ld a, [wPtT + 3]
    ld [hl+], a
    ld a, [wPtT + 7]
    ld [hl], a
    pop hl
    inc hl
    ld a, l
    ld [wPtHistN], a
    ld a, h
    ld [wPtHistN + 1], a
    ret

; Z if card D can go up now and no card still out could want it (aces and
; twos always; others when both stacks of the other colour are at rank - 1).
PtSafe:
    call PtUpOK
    ret nz
    ld a, d
    srl a
    srl a
    cp 2
    jr nc, .high
    xor a
    ret
.high:
    ld b, a                     ; rank - 1 (0-based rank)
    ld a, d
    and 3
    inc a
    and 2
    ld hl, wPtFound
    jr nz, .red
    inc hl                      ; black: diamonds and hearts
    ld a, [hl+]
    cp b
    jr c, .no
    ld a, [hl]
    cp b
    jr c, .no
    xor a
    ret
.red:
    ld a, [hl]                  ; red: clubs and spades
    cp b
    jr c, .no
    inc hl
    inc hl
    inc hl
    ld a, [hl]
    cp b
    jr c, .no
    xor a
    ret
.no:
    or 1
    ret

; Send up every card that is safe to, until none is.
PtAuto:
    ld a, 0
    ld [wPtT], a
    ; the racks
    ld c, 0
.cell:
    ld b, 0
    ld hl, wPtCell
    add hl, bc
    ld a, [hl]
    cp $FF
    jr z, .cn
    ld d, a
    push bc
    call PtSafe
    pop bc
    jr nz, .cn
    push bc
    ld a, c
    add a, 8
    ld b, a
    ld c, 12
    ld d, 1
    ld e, $80
    call PtMove
    pop bc
    ld a, 1
    ld [wPtT], a
.cn:
    inc c
    ld a, c
    cp 4
    jr nz, .cell
    ; the columns
    ld c, 0
.col:
    ld a, c
    push bc
    call PtTop
    pop bc
    cp $FF
    jr z, .nn
    ld d, a
    push bc
    call PtSafe
    pop bc
    jr nz, .nn
    push bc
    ld b, c
    ld c, 12
    ld d, 1
    ld e, $80
    call PtMove
    pop bc
    ld a, 1
    ld [wPtT], a
.nn:
    inc c
    ld a, c
    cp 8
    jr nz, .col
    ld a, [wPtT]
    and a
    jr nz, PtAuto
    ret

; Take back the last move and the cards that went up by themselves after it.
; NZ if there was nothing to take back.
PtUndo:
    ld a, [wPtHistN]
    ld l, a
    ld a, [wPtHistN + 1]
    ld h, a
    or l
    jr nz, .some
    or 1
    ret
.some:
    dec hl
    ld a, l
    ld [wPtHistN], a
    ld a, h
    ld [wPtHistN + 1], a
    add hl, hl
    add hl, hl
    ld de, wPtHist
    add hl, de
    ld a, [hl+]
    ld [wPtT + 5], a            ; from
    ld a, [hl+]
    ld [wPtT + 6], a            ; to
    ld a, [hl+]
    ld [wPtT + 3], a            ; count | $80
    ld [wPtT], a
    ld a, [hl]
    ld [wPtT + 7], a            ; the card
    call PtReverse
    ld a, [wPtT]
    bit 7, a
    jr nz, PtUndo               ; it went up by itself: take back the move before too
    xor a
    ret

PtReverse:
    ld a, [wPtT + 6]
    cp 12
    jr nz, .notup
    ld a, [wPtT + 7]
    ld d, a
    and 3
    ld c, a
    ld b, 0
    ld hl, wPtFound
    add hl, bc
    dec [hl]
    jr .back
.notup:
    cp 8
    jr c, .fromcol
    sub 8
    ld c, a
    ld b, 0
    ld hl, wPtCell
    add hl, bc
    ld d, [hl]
    ld [hl], $FF
.back:
    ; card D back where it came from
    ld a, [wPtT + 5]
    ld [wPtT + 6], a
    jp PtPlaceOne
.fromcol:
    ; the cards moved onto a column go back
    ld a, [wPtT + 3]
    and $7F
    ld d, a
    ld a, [wPtT + 6]
    ld b, a
    ld a, [wPtT + 5]
    ld c, a
    ld e, 0
    call PtMove
    ; that move was kept for undo: forget it
    ld hl, wPtHistN
    ld a, [hl]
    sub 1
    ld [hl+], a
    ld a, [hl]
    sbc a, 0
    ld [hl], a
    ret

; Z when all 52 cards are on the stacks.
PtWonQ:
    ld hl, wPtFound
    ld a, [hl+]
    add a, [hl]
    inc hl
    add a, [hl]
    inc hl
    add a, [hl]
    cp 52
    ret

; ---------------------------------------------------------------- the table
PtTableEnter:
    ld hl, ShadowOAM
    call HideFrom
    ld a, [wPtLive]
    and a
    jr nz, .draw
    call PtNewDeal
.draw:
    call PtDrawAll
    ld a, [wPtDone]
    and a
    jp nz, PtShowWon
    jp PtCursor

PtNewDeal:
    call PtDealCards
    ld a, 1
    ld [wPtLive], a
    xor a
    ld [wPtDone], a
    ld [wPtPause], a
    ld [wPtMoved], a
    ld [wPtSecs], a
    ld [wPtSecs + 1], a
    ld [wPtFrames], a
    ld [wPtCX], a
    ld [wPtNewBest], a
    inc a
    ld [wPtCY], a
    ld a, $FF
    ld [wPtSel], a
    ; the last deal played
    ld a, [wPtDeal]
    ld [PT_SAVE + 8], a
    ld a, [wPtDeal + 1]
    ld [PT_SAVE + 9], a
    call PtAuto
    ld hl, wPtHistN             ; cards that went up at the deal can't be taken back
    xor a
    ld [hl+], a
    ld [hl], a
    ret

PtDrawAll:
    ; row 0: the deal and the time
    ld a, 5
    ld bc, 0 * 256 + 0
    ld de, TxtPtBlank
    call PtText
    ld a, 6
    ld bc, 0 * 256 + 0
    ld de, TxtPtDeal
    call PtText
    ld a, [wPtDeal]
    ld l, a
    ld a, [wPtDeal + 1]
    ld h, a
    ld de, wPtBuf
    call PtNum16
    xor a
    ld [hl], a
    ld a, 7
    ld bc, 5 * 256 + 0
    ld de, wPtBuf
    call PtText
    call PtDrawTime
    ; row 3 and the margins stay table
    xor a
    ld [wTextAttr], a
    ld bc, 0 * 256 + 1
    ld de, 2 * 256 + 17
    call FillBox
    xor a
    ld bc, 18 * 256 + 1
    ld de, 2 * 256 + 17
    call FillBox
    xor a
    ld bc, 2 * 256 + 3
    ld de, 16 * 256 + 1
    call FillBox
    call PtDrawTop
    xor a
.col:
    push af
    call PtDrawCol
    pop af
    inc a
    cp 8
    jr nz, .col
    ret

PtDrawTime:
    ld a, $08 | 6
    ld [wTextAttr], a
    ld a, [wPtSecs]
    ld l, a
    ld a, [wPtSecs + 1]
    ld h, a
    ld bc, 15 * 256 + 0
    jp PutTime

; The palette for card A, picked up when wPtT+4 is not 0.
PtCardPal:
    and 3
    inc a
    and 2
    ld e, 1
    jr z, .b
    inc e
.b:
    ld a, [wPtT + 4]
    and a
    ret z
    inc e
    inc e
    ret

; Card A's top row at column B, row C (palette from PtCardPal).
PtCardTop:
    push af
    call PtCardPal
    pop af
    push af
    srl a
    srl a
    add a, PT_T_RANK
    call PutTile
    pop af
    push af
    and 3
    add a, PT_T_SUIT
    inc b
    call PutTile
    dec b
    pop af
    ret

; Card A's lower half (a big pip) at column B, row C.
PtCardPip:
    push af
    call PtCardPal
    pop af
    push af
    and 3
    add a, a
    add a, PT_T_PIP
    ld d, a
    call PutTile
    ld a, d
    inc a
    inc b
    call PutTile
    dec b
    pop af
    ret

; A whole card (2x2) at column B, row C.
PtCard2:
    call PtCardTop
    inc c
    call PtCardPip
    dec c
    ret

; A 2x2 outline from tile A at column B, row C, palette 0.
PtSlot:
    ld d, a
    ld e, 0
    call PutTile
    inc b
    ld a, d
    inc a
    call PutTile
    dec b
    inc c
    ld a, d
    add a, 2
    call PutTile
    inc b
    ld a, d
    add a, 3
    call PutTile
    dec b
    dec c
    ret

PtDrawTop:
    ld c, 0
.cell:
    push bc
    ld b, 0
    ld hl, wPtCell
    add hl, bc
    ld a, c
    add a, 8
    ld d, a                     ; this rack's place
    ld a, c
    add a, a
    add a, 2
    ld b, a
    ld c, 1
    ld a, [wPtSel]
    sub d
    ld a, 0
    jr nz, .ns
    inc a
.ns:
    ld [wPtT + 4], a
    ld a, [hl]
    cp $FF
    jr nz, .card
    ld a, PT_T_SLOT
    call PtSlot
    jr .next
.card:
    call PtCard2
.next:
    pop bc
    inc c
    ld a, c
    cp 4
    jr nz, .cell
    ; the suit stacks
    xor a
    ld [wPtT + 4], a
    ld c, 0
.found:
    push bc
    ld b, 0
    ld hl, wPtFound
    add hl, bc
    ld a, [hl]
    ld d, c                     ; the suit
    ld e, a
    ld a, c
    add a, a
    add a, 10
    ld b, a
    ld c, 1
    ld a, e
    and a
    jr nz, .up
    ld a, d
    add a, a
    add a, a
    add a, PT_T_FSLOT
    call PtSlot
    jr .fn
.up:
    dec a
    add a, a
    add a, a
    add a, d                    ; (count - 1) * 4 + suit
    call PtCard2
.fn:
    pop bc
    inc c
    ld a, c
    cp 4
    jr nz, .found
    ret

; Column A, rows 4-17.
PtDrawCol:
    ld [wPtT + 5], a
    add a, a
    add a, 2
    ld [wPtT + 6], a            ; its screen column
    xor a
    ld [wTextAttr], a
    ld a, [wPtT + 6]
    ld b, a
    ld c, 4
    ld de, 2 * 256 + 14
    xor a
    call FillBox
    ; how many cards are picked up from here
    ld a, [wPtSel]
    ld hl, wPtT + 5
    cp [hl]
    ld a, 0
    jr nz, .nosel
    ld a, [wPtT + 5]
    call PtRunLen
.nosel:
    ld [wPtT + 7], a
    ld a, [wPtT + 5]
    ld e, a
    ld d, 0
    ld hl, wPtLen
    add hl, de
    ld a, [hl]
    ld [wPtT + 3], a            ; cards in the column
    and a
    jr nz, .cards
    ld a, [wPtT + 6]
    ld b, a
    ld c, 4
    ld a, PT_T_SLOT
    jp PtSlot
.cards:
    ld c, 4
    ld d, 0                     ; the first card shown
    cp PT_ROWS + 1
    jr c, .all
    ; too long: the hidden cards' edges, then the last 12
    sub PT_ROWS - 1
    ld d, a
    push de
    ld a, [wPtT + 6]
    ld b, a
    ld e, 1
    ld a, PT_T_MORE
    call PutTile
    inc b
    ld a, PT_T_MORE + 1
    call PutTile
    pop de
    ld c, 5
.all:
    ld a, [wPtT + 5]
    call PtColPtr
    ld a, d
    add a, l
    ld l, a
    jr nc, .h
    inc h
.h:
    ld a, [wPtT + 6]
    ld b, a
.card:
    ; picked up if it is one of the last wPtT+7 cards
    ld a, [wPtT + 3]
    sub d
    push hl
    ld hl, wPtT + 7
    cp [hl]
    ld a, 0
    jr z, .p
    jr nc, .np
.p:
    inc a
.np:
    ld [wPtT + 4], a
    pop hl
    ld a, [hl+]
    push hl
    push de
    call PtCardTop
    pop de
    pop hl
    inc c
    inc d
    ld a, [wPtT + 3]
    cp d
    jr nz, .card
    dec hl
    ld a, [hl]
    jp PtCardPip

; The cursor: corners round the place it is on.
PtCursor:
    ld a, [wPtDone]
    ld hl, wPtPause
    or [hl]
    jr nz, .hide
    ld a, [wPtCX]
    add a, a
    add a, 2
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, [wPtCY]
    and a
    ld b, 8
    jr z, .put
    ld a, [wPtCX]
    ld e, a
    ld d, 0
    ld hl, wPtLen
    add hl, de
    ld a, [hl]
    and a
    jr z, .first
    cp PT_ROWS + 1
    jr c, .row
    ld a, PT_ROWS
.row:
    add a, 3
    jr .rows
.first:
    ld a, 4
.rows:
    add a, a
    add a, a
    add a, a
    ld b, a
.put:
    ld a, 10
    ld d, PT_T_CUR
    jp Corners
.hide:
    ld hl, ShadowOAM
    jp HideFrom

; The place under the cursor as a target: a rack, the stacks or a column.
PtTarget:
    ld a, [wPtCY]
    and a
    ld a, [wPtCX]
    ret nz
    cp 4
    jr nc, .up
    add a, 8
    ret
.up:
    ld a, 12
    ret

; ---------------------------------------------------------------- playing
PtTableUpdate:
    ld a, [wPtDone]
    and a
    jp nz, PtDoneUpdate
    ld a, [wPtPause]
    and a
    jp nz, PtPauseUpdate
    ld hl, wPtFrames
    inc [hl]
    ld a, [hl]
    cp 60
    jr c, .keys
    xor a
    ld [hl], a
    ld hl, wPtSecs
    call SecsTick
    call PtDrawTime
.keys:
    ld a, [wJoyPressed]
    bit 3, a
    jp nz, PtPauseOpen
    bit 2, a
    jp nz, PtUndoKey
    bit 1, a
    jr z, .a
    ld a, [wPtSel]
    cp $FF
    jp z, PtCursor
    ld a, $FF
    ld [wPtSel], a
    call PtDrawAll
    ld hl, SfxErase
    call SfxPlay
    jp PtCursor
.a:
    bit 0, a
    jp nz, PtPress
    ld a, [wJoyRep]
    and $F0
    jp z, PtCursor
    ld b, a
    ld a, [wPtCX]
    bit 4, b
    jr z, .l
    inc a
.l:
    bit 5, b
    jr z, .u
    dec a
.u:
    and 7
    ld [wPtCX], a
    bit 6, b
    jr z, .d
    xor a
    ld [wPtCY], a
.d:
    bit 7, b
    jr z, .moved
    ld a, 1
    ld [wPtCY], a
.moved:
    ld hl, SfxMove
    call SfxPlay
    jp PtCursor

PtUndoKey:
    ld a, $FF
    ld [wPtSel], a
    call PtUndo
    jr z, .done
    ld hl, SfxNope
    call SfxPlay
    jp PtCursor
.done:
    call PtDrawAll
    ld hl, SfxErase
    call SfxPlay
    jp PtCursor

PtPress:
    ld a, [wPtSel]
    cp $FF
    jr nz, .put
    ; pick up from the place under the cursor
    ld a, [wPtCY]
    and a
    ld a, [wPtCX]
    jr nz, .fromcol
    cp 4
    jr nc, .nope
    ld e, a
    ld d, 0
    ld hl, wPtCell
    add hl, de
    ld a, [hl]
    cp $FF
    jr z, .nope
    ld a, e
    add a, 8
    jr .pick
.fromcol:
    ld e, a
    ld d, 0
    ld hl, wPtLen
    add hl, de
    ld a, [hl]
    and a
    jr z, .nope
    ld a, e
.pick:
    ld [wPtSel], a
    call PtDrawAll
    ld hl, SfxFill
    call SfxPlay
    jp PtCursor
.nope:
    ld hl, SfxNope
    call SfxPlay
    jp PtCursor
.put:
    call PtTarget
    ld c, a
    ld a, [wPtSel]
    ld b, a
    cp c
    jr nz, .there
    ; the same place again: up to its stack, or to a free rack
    ld c, 12
    push bc
    call PtCount
    pop bc
    and a
    jr nz, .go
    ld a, b
    cp 8
    jr nc, .nope
    ld c, 8
.rack:
    push bc
    call PtCount
    pop bc
    and a
    jr nz, .go
    inc c
    ld a, c
    cp 12
    jr nz, .rack
    jr .nope
.there:
    push bc
    call PtCount
    pop bc
    and a
    jr z, .nope
.go:
    ld d, a
    ld e, 0
    call PtMove
    ld a, $FF
    ld [wPtSel], a
    call PtAuto
    call PtDrawAll
    ; the first move counts the deal as played
    ld a, [wPtMoved]
    and a
    jr nz, .counted
    inc a
    ld [wPtMoved], a
    ld hl, PT_SAVE + 2
    inc [hl]
    jr nz, .cs
    inc hl
    inc [hl]
.cs:
    call SaveGame
.counted:
    call PtWonQ
    jp z, PtWon
    ld hl, SfxOpen
    call SfxPlay
    jp PtCursor

; ---------------------------------------------------------------- won
PtWon:
    ld a, 1
    ld [wPtDone], a
    ld hl, PT_SAVE
    inc [hl]
    jr nz, .w
    inc hl
    inc [hl]
.w:
    ld hl, PT_SAVE + 6
    inc [hl]
    jr nz, .s
    dec [hl]
.s:
    ld a, [hl+]
    cp [hl]
    jr c, .bs
    ld [hl], a
.bs:
    ; the best time
    ld hl, PT_SAVE + 4
    ld de, wPtSecs
    call BetterTime
    jr nc, .nb
    ld a, [wPtSecs]
    ld [PT_SAVE + 4], a
    ld a, [wPtSecs + 1]
    ld [PT_SAVE + 5], a
    ld a, 1
    ld [wPtNewBest], a
.nb:
    ; deals 1-48 keep a mark
    ld a, [wPtDeal + 1]
    and a
    jr nz, .nm
    ld a, [wPtDeal]
    dec a
    cp 48
    jr nc, .nm
    ld c, a
    srl a
    srl a
    srl a
    ld e, a
    ld d, 0
    ld hl, PT_SAVE + 10
    add hl, de
    ld a, c
    and 7
    ld b, a
    ld a, 1
    inc b
.bit:
    dec b
    jr z, .set
    add a, a
    jr .bit
.set:
    or [hl]
    ld [hl], a
.nm:
    call SaveGame
    ld hl, SfxSolved
    call SfxPlay
PtShowWon:
    ld hl, ShadowOAM
    call HideFrom
    ld a, 7
    ld bc, 0 * 256 + 0
    ld de, TxtPtDone1
    call PtText
    call PtDrawTime
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtPtDone2
    call PtText
    ld a, [wPtNewBest]
    and a
    ret z
    ld a, 7
    ld bc, 10 * 256 + 0
    ld de, TxtPtNewBest
    jp PtText

PtDoneUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wPtDeal]
    ld l, a
    ld a, [wPtDeal + 1]
    ld h, a
    inc hl
    call PtClampDeal
    xor a
    ld [wPtLive], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxOpen
    jp SfxPlay
.b:
    ld a, [wJoyPressed]
    and PAD_B
    ret z
    jr PtToList

; Back to the deal screen. A deal played and not won ends the streak.
PtToList:
    ld a, [wPtDone]
    and a
    jr nz, .keep
    ld a, [wPtMoved]
    and a
    jr z, .keep
    xor a
    ld [PT_SAVE + 6], a
    call SaveGame
.keep:
    xor a
    ld [wPtMode], a
    ld [wPtLive], a
    ld a, [wPtDone]
    and a
    jr z, .sw
    ; after a win, the next deal is ready
    ld a, [wPtDeal]
    ld l, a
    ld a, [wPtDeal + 1]
    ld h, a
    inc hl
    call PtClampDeal
.sw:
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

; ---------------------------------------------------------------- pause
PtPauseOpen:
    ld a, 1
    ld [wPtPause], a
    ld hl, ShadowOAM
    call HideFrom
    ld a, 7
    ld bc, 0 * 256 + 0
    ld de, TxtPtPause1
    call PtText
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtPtPause2
    call PtText
    ld hl, SfxPause
    jp SfxPlay

PtPauseUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .sel
    xor a
    ld [wPtPause], a
    call PtDrawAll
    jp PtCursor
.sel:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .b
    ; deal the same cards again (still the same deal: no new count)
    ld a, [wPtMoved]
    push af
    call PtNewDeal
    pop af
    ld [wPtMoved], a
    call PtDrawAll
    ld hl, SfxErase
    call SfxPlay
    jp PtCursor
.b:
    and PAD_B
    ret z
    jp PtToList
