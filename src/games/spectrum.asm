; spectrum.asm - Spectrum: an 8x8 flipping-disc game against the computer.
;
; Setup (wSpMode 0): the computer's level: Cadet (most flips), Officer
; (good squares), Commander (looks two moves ahead). Play: d-pad moves, A
; places, B shows your legal moves, Start pauses. You play first.
;
; Board: 0 empty, 1 you, 2 the computer.

    jp SpEnter
    jp SpUpdate
    jp SpStatus

DEF SP_SCORE EQU wScores + 20   ; wins per level (3), losses per level (3)
DEF SP_ROW0  EQU 1
DEF SP_COL0  EQU 2

SECTION "Spectrum RAM", WRAM0[$D000]
wSpB:: ds 64
wSpB1:: ds 64
wSpB2:: ds 64
wSpMode:: ds 1
wSpLevel:: ds 1
wSpCX:: ds 1
wSpCY:: ds 1
wSpTurn:: ds 1                  ; 1 you, 2 the computer
wSpEnd:: ds 1
wSpPause:: ds 1
wSpHints:: ds 1
wSpDelay:: ds 1
wSpLast:: ds 1
wSpCan:: ds 1                   ; the side to move has a move
wSpPassed:: ds 1
; the move engine
wSpBP:: ds 2                    ; the board it works on
wSpPos:: ds 1
wSpSide:: ds 1
wSpOpp:: ds 1
wSpApply:: ds 1
wSpTotal:: ds 1
wSpDX:: ds 1
wSpDY:: ds 1
wSpX:: ds 1
wSpY:: ds 1
wSpN:: ds 1
wSpD:: ds 1
; the computer
wSpBest:: ds 2
wSpBestPos:: ds 1
wSpWorst:: ds 2
wSpM:: ds 1
wSpR:: ds 1
wSpAny:: ds 1
wSpEval:: ds 2
wSpYou:: ds 1
wSpCpu:: ds 1
wSpBuf:: ds 24
wSpT:: ds 4

SECTION "Spectrum code", ROMX, BANK[SPECTRUM_BANK]

SpStatus:
    ld hl, wStatusBuf
    ld de, TxtSpWins
.c:
    ld a, [de]
    and a
    jr z, .n
    ld [hl+], a
    inc de
    jr .c
.n:
    ld a, [SP_SCORE]
    ld b, a
    ld a, [SP_SCORE + 1]
    add a, b
    ld b, a
    ld a, [SP_SCORE + 2]
    add a, b
    cp 100
    jr c, .p
    ld a, 99
.p:
    call DecText
    xor a
    ld [hl], a
    ret

SpEnter:
    ld hl, $8000
    ld de, SpTiles
    ld bc, SpTilesEnd - SpTiles
    call LoadTiles
    ld de, SpPals
    xor a
    ld b, 8
    call SetPals
    ld de, SpObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, [wSpMode]
    and a
    jp nz, SpPlayEnter
    jp SpSetupEnter

SpUpdate:
    ld a, [wSpMode]
    and a
    jp z, SpSetupUpdate
    jp SpPlayUpdate

; ---------------------------------------------------------------- setup
SpSetupEnter:
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 1 * 256 + 1
    ld de, TxtSpTitle
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 12 * 256 + 3
    ld de, TxtSpRecord
    call PutText
    ld bc, 1 * 256 + 12
    ld de, TxtSpHelp1
    call PutText
    ld bc, 1 * 256 + 13
    ld de, TxtSpHelp2
    call PutText
    ld bc, 1 * 256 + 14
    ld de, TxtSpHelp3
    call PutText
    ld bc, 1 * 256 + 15
    ld de, TxtSpHelp4
    call PutText
    ld bc, 1 * 256 + 17
    ld de, TxtSpSel
    call PutText
    xor a
.l:
    push af
    call SpSetupLine
    pop af
    inc a
    cp 3
    jr c, .l
    ret

SpSetupLine:
    ld [wSpT], a
    ld b, a
    add a, a
    add a, b
    add a, 4
    ld c, a
    ld [wSpT + 1], a
    ld a, [wSpLevel]
    cp b
    ld a, $08 | 0
    jr nz, .a
    ld a, $08 | 7
.a:
    ld [wTextAttr], a
    ld a, [wSpT]
    add a, a
    ld e, a
    ld d, 0
    ld hl, SpLevelNames
    add hl, de
    ld a, [hl+]
    ld e, a
    ld d, [hl]
    ld b, 2
    call PutText
    ld a, [wSpT]
    ld b, a
    ld a, [wSpLevel]
    cp b
    ld a, "@" - 32
    jr z, .p
    xor a
.p:
    push af
    ld a, [wSpT + 1]
    ld c, a
    pop af
    ld b, 0
    ld e, $08 | 7
    call PutTile
    ; won and lost
    ld a, $08 | 0
    ld [wTextAttr], a
    ld hl, SP_SCORE
    ld a, [wSpT]
    add a, l
    ld l, a
    ld a, [hl]
    push hl
    ld hl, wSpBuf
    call NumText3
    pop hl
    push hl
    ld a, [wSpT + 1]
    ld c, a
    ld b, 12
    ld de, wSpBuf
    call PutText
    pop hl
    inc hl
    inc hl
    inc hl
    ld a, [hl]
    ld hl, wSpBuf
    call NumText3
    ld a, [wSpT + 1]
    ld c, a
    ld b, 16
    ld de, wSpBuf
    jp PutText

SpSetupUpdate:
    ld a, [wJoyRep]
    and PAD_UP | PAD_DOWN
    jr z, .keys
    ld b, a
    ld a, [wSpLevel]
    ld [wSpT + 2], a
    bit 6, b
    jr z, .dn
    and a
    jr nz, .u
    ld a, 3
.u:
    dec a
    jr .set
.dn:
    inc a
    cp 3
    jr c, .set
    xor a
.set:
    ld [wSpLevel], a
    ld a, [wSpT + 2]
    call SpSetupLine
    ld a, [wSpLevel]
    call SpSetupLine
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, 1
    ld [wSpMode], a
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

; ---------------------------------------------------------------- the engine
; A = the discs flipped by playing wSpPos for wSpSide on the board at wSpBP
; (0: not a legal move). With wSpApply set, the move is made.
SpMove:
    ld a, [wSpBP]
    ld l, a
    ld a, [wSpBP + 1]
    ld h, a
    ld a, [wSpPos]
    ld e, a
    ld d, 0
    add hl, de
    ld a, [hl]
    and a
    ld a, 0
    ret nz
    ld [wSpTotal], a
    ld a, [wSpSide]
    xor 3
    ld [wSpOpp], a
    xor a
.dir:
    ld [wSpD], a
    add a, a
    ld e, a
    ld d, 0
    ld hl, SpDirs
    add hl, de
    ld a, [hl+]
    ld [wSpDX], a
    ld a, [hl]
    ld [wSpDY], a
    ld a, [wSpPos]
    and 7
    ld [wSpX], a
    ld a, [wSpPos]
    rrca
    rrca
    rrca
    and 7
    ld [wSpY], a
    xor a
    ld [wSpN], a
.walk:
    ld a, [wSpDX]
    ld b, a
    ld a, [wSpX]
    add a, b
    cp 8
    jr nc, .next
    ld [wSpX], a
    ld c, a
    ld a, [wSpDY]
    ld b, a
    ld a, [wSpY]
    add a, b
    cp 8
    jr nc, .next
    ld [wSpY], a
    call SpCell                 ; A = the cell at wSpX/wSpY, HL = it
    ld b, a
    ld a, [wSpOpp]
    cp b
    jr nz, .end
    ld hl, wSpN
    inc [hl]
    jr .walk
.end:
    ld a, [wSpSide]
    cp b
    jr nz, .next
    ld a, [wSpN]
    and a
    jr z, .next
    ld b, a
    ld a, [wSpTotal]
    add a, b
    ld [wSpTotal], a
    ld a, [wSpApply]
    and a
    jr z, .next
    ; flip the line back toward the new disc
.flip:
    ld a, [wSpDX]
    ld b, a
    ld a, [wSpX]
    sub b
    ld [wSpX], a
    ld a, [wSpDY]
    ld b, a
    ld a, [wSpY]
    sub b
    ld [wSpY], a
    call SpCell
    ld a, [wSpSide]
    ld [hl], a
    ld hl, wSpN
    dec [hl]
    jr nz, .flip
.next:
    ld a, [wSpD]
    inc a
    cp 8
    jp c, .dir
    ld a, [wSpApply]
    and a
    jr z, .ret
    ld a, [wSpTotal]
    and a
    jr z, .ret
    ld a, [wSpBP]
    ld l, a
    ld a, [wSpBP + 1]
    ld h, a
    ld a, [wSpPos]
    ld e, a
    ld d, 0
    add hl, de
    ld a, [wSpSide]
    ld [hl], a
.ret:
    ld a, [wSpTotal]
    ret

; HL = the cell at wSpX, wSpY of the board at wSpBP; A = its value.
SpCell:
    ld a, [wSpY]
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [wSpX]
    add a, b
    ld e, a
    ld d, 0
    ld a, [wSpBP]
    ld l, a
    ld a, [wSpBP + 1]
    ld h, a
    add hl, de
    ld a, [hl]
    ret

; Point the engine at board HL.
SpUse:
    ld a, l
    ld [wSpBP], a
    ld a, h
    ld [wSpBP + 1], a
    ret

; Carry set if wSpSide has a legal move on the board at wSpBP.
SpHasMove:
    xor a
    ld [wSpApply], a
.l:
    ld [wSpPos], a
    call SpMove
    and a
    scf
    ret nz
    ld a, [wSpPos]
    inc a
    cp 64
    jr c, .l
    and a
    ret

; wSpEval = the computer's weights minus yours on the board at wSpBP.
SpEvaluate:
    ld a, [wSpBP]
    ld l, a
    ld a, [wSpBP + 1]
    ld h, a
    ld de, SpWeights
    ld bc, 0
    ld a, 64
.l:
    push af
    ld a, [de]
    push de
    ld e, a
    ld d, 0
    bit 7, a
    jr z, .pos
    dec d
.pos:
    ld a, [hl+]
    cp 2
    jr z, .add
    cp 1
    jr nz, .skip
    ; minus
    ld a, c
    sub e
    ld c, a
    ld a, b
    sbc a, d
    ld b, a
    jr .skip
.add:
    ld a, c
    add a, e
    ld c, a
    ld a, b
    adc a, d
    ld b, a
.skip:
    pop de
    inc de
    pop af
    dec a
    jr nz, .l
    ld a, c
    ld [wSpEval], a
    ld a, b
    ld [wSpEval + 1], a
    ret

; Carry set if the signed 16-bit value BC is less than DE.
SpLess:
    ld a, b
    xor $80
    ld b, a
    ld a, d
    xor $80
    ld d, a
    ld a, c
    sub e
    ld a, b
    sbc a, d
    push af
    ld a, b
    xor $80
    ld b, a
    ld a, d
    xor $80
    ld d, a
    pop af
    ret

; ---------------------------------------------------------------- the computer's move
; wSpBestPos = the computer's choice (the board has a move for it).
SpThink:
    ld hl, $8000                ; the lowest score
    ld a, l
    ld [wSpBest], a
    ld a, h
    ld [wSpBest + 1], a
    ld a, $FF
    ld [wSpBestPos], a
    xor a
.m:
    ld [wSpM], a
    ld [wSpPos], a
    ld hl, wSpB
    call SpUse
    ld a, 2
    ld [wSpSide], a
    xor a
    ld [wSpApply], a
    call SpMove
    and a
    jp z, .nextm
    ld [wSpT + 3], a            ; flips
    ld a, [wSpLevel]
    and a
    jr nz, .lv2
    ; Cadet: the most flips
    ld a, [wSpT + 3]
    ld c, a
    ld b, 0
    jp .score
.lv2:
    cp 1
    jr nz, .lv3
    ; Officer: the square's worth, plus the flips
    ld a, [wSpM]
    ld e, a
    ld d, 0
    ld hl, SpWeights
    add hl, de
    ld a, [hl]
    ld c, a
    ld b, 0
    bit 7, a
    jr z, .w
    dec b
.w:
    ld a, [wSpT + 3]
    add a, c
    ld c, a
    ld a, b
    adc a, 0
    ld b, a
    jp .score
.lv3:
    ; Commander: assume your best reply
    ld hl, wSpB1
    ld de, wSpB
    ld bc, 64
    call MemCopy
    ld hl, wSpB1
    call SpUse
    ld a, [wSpM]
    ld [wSpPos], a
    ld a, 1
    ld [wSpApply], a
    call SpMove
    ld hl, $7FFF
    ld a, l
    ld [wSpWorst], a
    ld a, h
    ld [wSpWorst + 1], a
    xor a
    ld [wSpAny], a
.r:
    ld [wSpR], a
    ld [wSpPos], a
    ld hl, wSpB1
    call SpUse
    ld a, 1
    ld [wSpSide], a
    xor a
    ld [wSpApply], a
    call SpMove
    and a
    jr z, .nextr
    ld a, 1
    ld [wSpAny], a
    ld hl, wSpB2
    ld de, wSpB1
    ld bc, 64
    call MemCopy
    ld hl, wSpB2
    call SpUse
    ld a, 1
    ld [wSpApply], a
    call SpMove
    call SpEvaluate
    ld a, [wSpEval]
    ld c, a
    ld a, [wSpEval + 1]
    ld b, a
    ld a, [wSpWorst]
    ld e, a
    ld a, [wSpWorst + 1]
    ld d, a
    call SpLess
    jr nc, .nextr
    ld a, c
    ld [wSpWorst], a
    ld a, b
    ld [wSpWorst + 1], a
.nextr:
    ld a, [wSpR]
    inc a
    cp 64
    jr c, .r
    ld a, [wSpAny]
    and a
    jr nz, .haveworst
    ld hl, wSpB1
    call SpUse
    call SpEvaluate
    ld a, [wSpEval]
    ld [wSpWorst], a
    ld a, [wSpEval + 1]
    ld [wSpWorst + 1], a
.haveworst:
    ld a, [wSpWorst]
    ld c, a
    ld a, [wSpWorst + 1]
    ld b, a
.score:
    ; better than the best so far? (ties: a coin toss)
    ld a, [wSpBest]
    ld e, a
    ld a, [wSpBest + 1]
    ld d, a
    push bc
    push de
    call SpLess                 ; BC < DE: worse
    pop de
    pop bc
    jr c, .nextm
    ld a, c
    cp e
    jr nz, .take
    ld a, b
    cp d
    jr nz, .take
    call Rand
    and 1
    jr z, .nextm
.take:
    ld a, c
    ld [wSpBest], a
    ld a, b
    ld [wSpBest + 1], a
    ld a, [wSpM]
    ld [wSpBestPos], a
.nextm:
    ld a, [wSpM]
    inc a
    cp 64
    jp c, .m
    ret

; ---------------------------------------------------------------- play
SpPlayEnter:
    call SpNew
    jp SpCursor

SpNew:
    ld hl, wSpB
    ld bc, 64
    xor a
    call MemFill
    ld a, 1
    ld [wSpB + 3 * 8 + 4], a
    ld [wSpB + 4 * 8 + 3], a
    ld a, 2
    ld [wSpB + 3 * 8 + 3], a
    ld [wSpB + 4 * 8 + 4], a
    xor a
    ld [wSpEnd], a
    ld [wSpPause], a
    ld [wSpPassed], a
    ld a, $FF
    ld [wSpLast], a
    ld a, 2
    ld [wSpCX], a
    ld a, 3
    ld [wSpCY], a
    ld a, 1
    ld [wSpTurn], a
    call SpBeginTurn
    jp SpDrawAll

; Who can move: if the side to move can't, it passes; if neither can, it's over.
SpBeginTurn:
    ld hl, wSpB
    call SpUse
    ld a, [wSpTurn]
    ld [wSpSide], a
    call SpHasMove
    ld a, 0
    rla
    ld [wSpCan], a
    and a
    jr nz, .go
    ; the other side?
    ld a, [wSpTurn]
    xor 3
    ld [wSpSide], a
    call SpHasMove
    jp nc, SpGameOver
.go:
    ld a, [wSpTurn]
    cp 2
    jr nz, .you
    ld a, 40
    ld [wSpDelay], a
    ld de, TxtSpThinking
    ld a, [wSpCan]
    and a
    jr nz, .msg
    ld de, TxtSpCpuPass
    jr .msg
.you:
    ld a, 50
    ld [wSpDelay], a
    ld de, TxtSpYourMove
    ld a, [wSpCan]
    and a
    jr nz, .msg
    ld de, TxtSpYouPass
.msg:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 17
    jp PutText

SpDrawAll:
    xor a
.l:
    push af
    call SpDrawCell
    pop af
    inc a
    cp 64
    jr c, .l
    jp SpScore

; Draw square A.
SpDrawCell:
    ld [wSpT], a
    ld e, a
    ld d, 0
    ld hl, wSpB
    add hl, de
    ld a, [hl]
    and a
    jr nz, .disc
    ; a hint dot where you could play
    ld a, [wSpHints]
    and a
    jr z, .disc
    ld a, [wSpTurn]
    cp 1
    ld a, 0
    jr nz, .disc
    ld hl, wSpB
    call SpUse
    ld a, [wSpT]
    ld [wSpPos], a
    ld a, 1
    ld [wSpSide], a
    xor a
    ld [wSpApply], a
    call SpMove
    and a
    ld a, 0
    jr z, .disc
    ld a, 3
.disc:
    add a, a
    add a, a
    add a, SP_T_CELL
    ld d, a
    ld e, 1
    ld a, [wSpLast]
    ld b, a
    ld a, [wSpT]
    cp b
    jr nz, .pal
    ld e, 2
.pal:
    ld a, [wSpT]
    and 7
    add a, a
    add a, SP_COL0
    ld b, a
    ld a, [wSpT]
    rrca
    rrca
    rrca
    and 7
    add a, a
    add a, SP_ROW0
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
    jp PutTile

; Row 0: the discs each side holds.
SpScore:
    ld hl, wSpB
    ld bc, 0
    ld d, 64
.c:
    ld a, [hl+]
    cp 1
    jr nz, .n1
    inc b
.n1:
    cp 2
    jr nz, .n2
    inc c
.n2:
    dec d
    jr nz, .c
    ld a, b
    ld [wSpYou], a
    ld a, c
    ld [wSpCpu], a
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtSpBlank
    call PutText
    ld bc, 2 * 256 + 0
    ld de, TxtSpYou
    call PutText
    ld a, SP_T_SMALL
    ld e, 3
    ld bc, 6 * 256 + 0
    call PutTile
    ld a, [wSpYou]
    ld hl, wSpBuf
    call DecText
    xor a
    ld [hl], a
    ld bc, 7 * 256 + 0
    ld de, wSpBuf
    call PutText
    ld bc, 11 * 256 + 0
    ld de, TxtSpCpu
    call PutText
    ld a, SP_T_SMALL + 1
    ld e, 3
    ld bc, 15 * 256 + 0
    call PutTile
    ld a, [wSpCpu]
    ld hl, wSpBuf
    call DecText
    xor a
    ld [hl], a
    ld bc, 16 * 256 + 0
    ld de, wSpBuf
    jp PutText

SpCursor:
    ld a, [wSpEnd]
    ld b, a
    ld a, [wSpPause]
    or b
    jr nz, .hide
    ld a, [wSpTurn]
    cp 1
    jr nz, .hide
    ld a, [wSpCY]
    add a, a
    add a, SP_ROW0
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [wSpCX]
    add a, a
    add a, SP_COL0
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, 10
    ld d, SP_T_CUR
    jp Corners
.hide:
    ld hl, ShadowOAM
    jp HideFrom

SpPlayUpdate:
    ld a, [wSpEnd]
    and a
    jp nz, SpEndUpdate
    ld a, [wSpPause]
    and a
    jp nz, SpPauseUpdate
    ld a, [wJoyPressed]
    bit 3, a
    jp nz, SpPauseOpen
    ld a, [wSpTurn]
    cp 2
    jp z, SpCpuTurn
    ; your turn
    ld a, [wSpCan]
    and a
    jr nz, .input
    ld hl, wSpDelay
    dec [hl]
    ret nz
    ld a, 2
    ld [wSpTurn], a
    call SpBeginTurn
    jp SpCursor
.input:
    ld a, [wJoyPressed]
    bit 1, a
    jr z, .a
    ld a, [wSpHints]
    xor 1
    ld [wSpHints], a
    call SpDrawAll
    ld hl, SfxMove
    jp SfxPlay
.a:
    bit 0, a
    jr z, .move
    ld hl, wSpB
    call SpUse
    ld a, [wSpCY]
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [wSpCX]
    add a, b
    ld [wSpPos], a
    ld a, 1
    ld [wSpSide], a
    ld [wSpApply], a
    call SpMove
    and a
    jr nz, .placed
    ld hl, SfxNope
    jp SfxPlay
.placed:
    ld a, $FF
    ld [wSpLast], a
    ld hl, SfxFill
    call SfxPlay
    ld a, 2
    ld [wSpTurn], a
    call SpDrawAll
    call SpBeginTurn
    jp SpCursor
.move:
    ld a, [wJoyRep]
    and $F0
    jp z, SpCursor
    ld b, a
    ld a, [wSpCX]
    bit 4, b
    jr z, .l
    inc a
.l:
    bit 5, b
    jr z, .x
    dec a
.x:
    and 7
    ld [wSpCX], a
    ld a, [wSpCY]
    bit 7, b
    jr z, .u
    inc a
.u:
    bit 6, b
    jr z, .y
    dec a
.y:
    and 7
    ld [wSpCY], a
    ld a, $42
    call SfxDrum
    jp SpCursor

SpCpuTurn:
    call SpCursor
    ld hl, wSpDelay
    dec [hl]
    ret nz
    ld a, [wSpCan]
    and a
    jr z, .pass
    call SpThink
    ld hl, wSpB
    call SpUse
    ld a, [wSpBestPos]
    ld [wSpPos], a
    ld [wSpLast], a
    ld a, 2
    ld [wSpSide], a
    ld a, 1
    ld [wSpApply], a
    call SpMove
    ld hl, SfxCross
    call SfxPlay
.pass:
    ld a, 1
    ld [wSpTurn], a
    call SpDrawAll
    call SpBeginTurn
    jp SpCursor

SpGameOver:
    ld a, 1
    ld [wSpEnd], a
    call SpScore
    ld a, [wSpYou]
    ld b, a
    ld a, [wSpCpu]
    cp b
    jr z, .draw
    jr c, .win
    ; the computer wins
    ld a, [wSpLevel]
    add a, 3
    ld de, TxtSpLose
    ld hl, SfxNope
    jr .rec
.win:
    ld a, [wSpLevel]
    ld de, TxtSpWin
    ld hl, SfxSolved
.rec:
    push de
    push hl
    ld e, a
    ld d, 0
    ld hl, SP_SCORE
    add hl, de
    ld a, [hl]
    cp 255
    jr z, .full
    inc [hl]
.full:
    call SaveGame
    pop hl
    call SfxPlay
    pop de
    jr .msg
.draw:
    ld de, TxtSpDraw
.msg:
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 17
    call PutText
    jp SpCursor

SpEndUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    call SpNew
    jp SpCursor
.b:
    ld a, [wJoyPressed]
    and PAD_B
    ret z
SpToSetup:
    xor a
    ld [wSpMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

SpPauseOpen:
    ld a, 1
    ld [wSpPause], a
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 0 * 256 + 17
    ld de, TxtSpPause
    call PutText
    call SpCursor
    ld hl, SfxPause
    jp SfxPlay

SpPauseUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .sel
    xor a
    ld [wSpPause], a
    call SpBeginTurnMsg
    call SpCursor
    ld hl, SfxPause
    jp SfxPlay
.sel:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .b
    xor a
    ld [wSpPause], a
    call SpNew
    jp SpCursor
.b:
    bit 1, a
    ret z
    jp SpToSetup

; The turn line again after a pause.
SpBeginTurnMsg:
    ld a, [wSpTurn]
    cp 2
    ld de, TxtSpThinking
    jr z, .m
    ld de, TxtSpYourMove
.m:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 17
    jp PutText
