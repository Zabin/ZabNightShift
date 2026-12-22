; tracking.asm - Tracking Pass: hold the antenna on a satellite crossing the sky.
;
; A shift is 5 passes. Each pass: a briefing, AOS countdown, the pass itself,
; then LOS with the data received. The d-pad slews the antenna (it has some
; weight to it); holding A slews faster but heats the drive, and an
; overheated drive can't boost until it cools. Within 3 pixels the link is
; strong, within 7 weak.
;
; Positions are pixels * 16; speeds are pixels/16 per frame.

    jp TpEnter
    jp TpUpdate
    jp TpStatus

DEF TP_SCORE  EQU wScores + 26  ; best shift % (1), shifts done (2)
DEF TP_ACCEL  EQU 2
DEF TP_MAX    EQU 20            ; 1.25 px a frame
DEF TP_BOOST  EQU 40            ; 2.5 px a frame

SECTION "Tracking RAM", WRAM0[$D000]
wTpPhase:: ds 1                 ; 0 brief, 1 AOS, 2 tracking, 3 LOS, 4 shift done
wTpPass:: ds 1
wTpPos:: ds 2                   ; index into the pass table, 8.8
wTpSX:: ds 1
wTpSY:: ds 1
wTpRX:: ds 2
wTpRY:: ds 2
wTpVX:: ds 1
wTpVY:: ds 1
wTpHeat:: ds 1
wTpOver:: ds 1
wTpData:: ds 2
wTpLock:: ds 1
wTpTimer:: ds 1
wTpPct:: ds 5
wTpShowPct:: ds 1
wTpNewBest:: ds 1
wTpAxisHeld:: ds 1
wTpBuf:: ds 24

SECTION "Tracking code", ROMX, BANK[TRACKING_BANK]

TpStatus:
    ld hl, wStatusBuf
    ld de, TxtTpStatus
.c:
    ld a, [de]
    and a
    jr z, .n
    ld [hl+], a
    inc de
    jr .c
.n:
    ld a, [TP_SCORE]
    cp 100
    jr c, .p
    ld a, 99
    jr .p2
.p:
    and a
    jr nz, .p2
    ld a, "-"
    ld [hl+], a
    ld [hl+], a
    jr .e
.p2:
    call DecText
    ld a, "%"
    ld [hl+], a
.e:
    xor a
    ld [hl], a
    ret

TpEnter:
    ld hl, $8000
    ld de, TpTiles
    ld bc, TpTilesEnd - TpTiles
    call LoadTiles
    ld de, TpPals
    xor a
    ld b, 8
    call SetPals
    ld de, TpObjPals
    ld a, 8
    ld b, 3
    call SetPals
    call TpPlot
    xor a
    ld [wTpPass], a
    jp TpBrief

; The sky plot on rows 1-16.
TpPlot:
    ld hl, wMapT + 32
    ld de, TpMap + 32
    ld bc, 32 * 16
    call MemCopy
    ld hl, wMapA + 32
    ld bc, 32 * 16
    ld a, 1
    call MemFill
    ld a, [wMapDirty]
    or 3
    ld [wMapDirty], a
    ret

; Clear rows 0 and 17.
TpBars:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 0
    ld de, TxtTpBlank
    call PutText
    ld bc, 0 * 256 + 17
    ld de, TxtTpBlank
    jp PutText

; ---------------------------------------------------------------- briefing
TpBrief:
    xor a
    ld [wTpPhase], a
    call TpPlot
    call TpBars
    ld hl, ShadowOAM
    call HideFrom
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 1 * 256 + 0
    ld de, TxtTpTitle
    call PutText
    ; the briefing sits in a box over the plot
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 1 * 256 + 4
    ld de, 18 * 256 + 10
    xor a
    call FillBox
    ld a, $08 | 7
    ld [wTextAttr], a
    ld hl, wTpBuf
    ld de, TxtTpPass
    call TpCat
    ld a, [wTpPass]
    inc a
    call DecText
    ld de, TxtTpOf
    call TpCat
    xor a
    ld [hl], a
    ld bc, 2 * 256 + 5
    ld de, wTpBuf
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld hl, wTpBuf
    ld de, TxtTpMaxEl
    call TpCat
    ld a, [wTpPass]
    ld e, a
    ld d, 0
    push hl
    ld hl, TpMaxEl
    add hl, de
    ld a, [hl]
    pop hl
    call DecText
    xor a
    ld [hl], a
    ld bc, 2 * 256 + 6
    ld de, wTpBuf
    call PutText
    ld bc, 1 * 256 + 8
    ld de, TxtTpHelp1
    call PutText
    ld bc, 1 * 256 + 9
    ld de, TxtTpHelp2
    call PutText
    ld bc, 1 * 256 + 10
    ld de, TxtTpHelp3
    call PutText
    ld bc, 1 * 256 + 11
    ld de, TxtTpHelp4
    call PutText
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 2 * 256 + 13
    ld de, TxtTpReady
    jp PutText

; Copy the text DE to HL (no 0); HL moves on.
TpCat:
    ld a, [de]
    and a
    ret z
    ld [hl+], a
    inc de
    jr TpCat

TpUpdate:
    ld a, [wTpPhase]
    and a
    jr z, .brief
    cp 1
    jp z, TpAos
    cp 2
    jp z, TpTrack
    cp 3
    jp z, TpLosUpdate
    jp TpShiftUpdate
.brief:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ; AOS: the antenna parks at the zenith, the satellite waits on the horizon
    call TpPlot
    call TpBars
    ld a, 1
    ld [wTpPhase], a
    ld a, 120
    ld [wTpTimer], a
    xor a
    ld [wTpPos], a
    ld [wTpPos + 1], a
    ld [wTpVX], a
    ld [wTpVY], a
    ld [wTpHeat], a
    ld [wTpOver], a
    ld [wTpData], a
    ld [wTpData + 1], a
    ld [wTpLock], a
    ld hl, 80 * 16
    ld a, l
    ld [wTpRX], a
    ld a, h
    ld [wTpRX + 1], a
    ld hl, 72 * 16
    ld a, l
    ld [wTpRY], a
    ld a, h
    ld [wTpRY + 1], a
    call TpSatPos
    call TpStatusLine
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

; ---------------------------------------------------------------- the pass
TpAos:
    call TpDraw
    ld hl, wTpTimer
    dec [hl]
    jr z, .go
    ld a, [hl]
    and 63
    cp 55
    ret nz
    ; "AOS IN n"
    ld a, $08 | 7
    ld [wTextAttr], a
    ld hl, wTpBuf
    ld de, TxtTpAos
    call TpCat
    ld a, [wTpTimer]
    rlca
    rlca
    and 3
    inc a
    call DecText
    ld a, " "
    ld [hl+], a
    xor a
    ld [hl], a
    ld bc, 1 * 256 + 0
    ld de, wTpBuf
    call PutText
    ld a, $42
    jp SfxDrum
.go:
    ld a, 2
    ld [wTpPhase], a
    jp TpStatusLine

TpTrack:
    ; the satellite moves on
    ld a, [wTpPass]
    add a, a
    ld e, a
    ld d, 0
    ld hl, TpSpeed
    add hl, de
    ld a, [hl+]
    ld b, [hl]
    ld c, a
    ld a, [wTpPos]
    add a, c
    ld [wTpPos], a
    ld a, [wTpPos + 1]
    adc a, b
    jp c, TpLos
    ld [wTpPos + 1], a
    call TpSatPos
    call TpSteer
    call TpLink
    jp TpDraw

; wTpSX / wTpSY from the pass table.
TpSatPos:
    ld a, [wTpPass]
    add a, a
    ld e, a
    ld d, 0
    ld hl, TpPassTable
    add hl, de
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld a, [wTpPos + 1]
    ld e, a
    ld d, 0
    add hl, de
    add hl, de
    ld a, [hl+]
    ld [wTpSX], a
    ld a, [hl]
    ld [wTpSY], a
    ret

; The antenna: the d-pad pushes it, it coasts to a stop, A boosts.
TpSteer:
    ; boost and heat
    ld a, [wJoyHeld]
    ld b, a
    and $F0
    ld c, a                     ; moving at all
    ld a, [wTpOver]
    and a
    jr nz, .cool
    bit 0, b
    jr z, .cool
    ld a, c
    and a
    jr z, .cool
    ld hl, wTpHeat
    ld a, [hl]
    add a, 3
    jr nc, .h
    ld a, 255
    ld [hl], a
    ld a, 1
    ld [wTpOver], a
    ld hl, SfxNope
    call SfxPlay
    jr .axes
.h:
    ld [hl], a
    jr .axes
.cool:
    ld hl, wTpHeat
    ld a, [hl]
    and a
    jr z, .cold
    dec [hl]
.cold:
    ld a, [wTpOver]
    and a
    jr z, .axes
    ld a, [hl]
    cp 64
    jr nc, .axes
    xor a
    ld [wTpOver], a
.axes:
    ; the top speed now
    ld d, TP_MAX
    ld a, [wTpOver]
    and a
    jr nz, .spd
    bit 0, b
    jr z, .spd
    ld d, TP_BOOST
.spd:
    ; x: left bit 5, right bit 4
    ld a, b
    and PAD_LEFT | PAD_RIGHT
    rrca
    rrca
    rrca
    rrca                        ; bit 0 right, bit 1 left
    ld hl, wTpVX
    call TpAxis
    ld a, b
    and PAD_UP | PAD_DOWN
    swap a                      ; bit 2 up, bit 3 down
    rrca
    rrca                        ; bit 0 up, bit 1 down
    ; swap so bit 0 = plus (down), bit 1 = minus (up)
    ld c, a
    and 1
    add a, a
    ld e, a
    ld a, c
    and 2
    rrca
    or e
    ld hl, wTpVY
    call TpAxis
    ; positions
    ld hl, wTpRX
    ld a, [wTpVX]
    ld de, 8 * 16
    ld bc, 152 * 16
    call TpMoveAxis
    ld hl, wTpRY
    ld a, [wTpVY]
    ld de, 12 * 16
    ld bc, 132 * 16
    jp TpMoveAxis

; Speed at HL: A bit 0 pushes it up (+), bit 1 down (-), else it slows by
; TP_ACCEL toward 0. D = the top speed. Keeps B and D.
TpAxis:
    ld c, a
    ld a, [hl]
    bit 0, c
    jr z, .minus
    add a, TP_ACCEL
    bit 7, a
    jr nz, .st                  ; still negative: fine
    cp d
    jr c, .st
    ld a, d
    jr .st
.minus:
    bit 1, c
    jr z, .slow
    sub TP_ACCEL
    bit 7, a
    jr z, .st
    ld e, a
    xor $FF
    inc a                       ; |v|
    cp d
    ld a, e
    jr c, .st
    ld a, d
    cpl
    inc a
    jr .st
.slow:
    and a
    ret z
    bit 7, a
    jr nz, .neg
    sub TP_ACCEL
    jr nc, .st
    xor a
    jr .st
.neg:
    add a, TP_ACCEL
    jr nc, .st
    xor a
.st:
    ld [hl], a
    ret

; Position (16-bit) at HL plus signed A, kept between DE and BC.
TpMoveAxis:
    push de
    ld e, a
    ld d, 0
    bit 7, a
    jr z, .p
    dec d
.p:
    push hl
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    add hl, de
    ld a, c
    sub l
    ld a, b
    sbc a, h
    jr nc, .nothigh
    ld h, b
    ld l, c
.nothigh:
    pop de
    pop bc
    ld a, l
    sub c
    ld a, h
    sbc a, b
    jr nc, .store
    ld h, b
    ld l, c
.store:
    ld a, l
    ld [de], a
    inc de
    ld a, h
    ld [de], a
    ret

; Lock: within 3 pixels strong (2 a frame), within 7 weak (1).
TpLink:
    call TpRX
    ld b, a
    ld a, [wTpSX]
    sub b
    jr nc, .ax
    cpl
    inc a
.ax:
    ld c, a
    call TpRY
    ld b, a
    ld a, [wTpSY]
    sub b
    jr nc, .ay
    cpl
    inc a
.ay:
    cp c
    jr nc, .m
    ld a, c
.m:
    ld b, 2
    cp 4
    jr c, .add
    ld b, 1
    cp 8
    jr c, .add
    ld b, 0
.add:
    ld a, b
    ld c, a
    ld a, [wTpLock]
    ld [wTpBuf + 20], a
    ld a, c
    ld [wTpLock], a
    ld hl, wTpData
    add a, [hl]
    ld [hl+], a
    jr nc, .bar
    inc [hl]
.bar:
    ; the lock word changes: redraw it
    ld a, [wTpBuf + 20]
    and a
    jr z, .was0
    ld a, [wTpLock]
    and a
    jr nz, .same
    jr .word
.was0:
    ld a, [wTpLock]
    and a
    jr z, .same
.word:
    call TpLockWord
.same:
    ld a, [wFrame]
    and 7
    ret nz
    jp TpBarsDraw

; A = the antenna's x / y in pixels.
TpRX:
    ld a, [wTpRX]
    ld l, a
    ld a, [wTpRX + 1]
    jr TpPix
TpRY:
    ld a, [wTpRY]
    ld l, a
    ld a, [wTpRY + 1]
TpPix:
    ld h, a
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    ld a, l
    ret

TpDraw:
    ; the satellite (sprite 4), blinking during AOS
    ld hl, ShadowOAM + 4 * 4
    ld a, [wTpPhase]
    cp 1
    jr nz, .sat
    ld a, [wFrame]
    and 8
    jr z, .sat
    xor a
    ld [hl], a
    jr .ret
.sat:
    ld a, [wTpSY]
    sub 3
    ld b, a
    ld a, [wTpSX]
    sub 4
    ld c, a
    ld d, TP_T_SAT
    ld e, 0
    call Obj8
.ret:
    ; the antenna: green brackets when locked
    ld a, [wTpLock]
    and a
    ld a, 1
    jr z, .pal
    inc a
.pal:
    ld [wCornerPal], a
    call TpRY
    sub 4
    ld b, a
    call TpRX
    sub 4
    ld c, a
    ld a, 2
    ld d, TP_T_CUR
    jp Corners

; Row 0: the pass, and LOCK when the link is up.
TpStatusLine:
    call TpBars
    ld a, $08 | 0
    ld [wTextAttr], a
    ld hl, wTpBuf
    ld de, TxtTpPass
    call TpCat
    ld a, [wTpPass]
    inc a
    call DecText
    ld de, TxtTpOf
    call TpCat
    xor a
    ld [hl], a
    ld bc, 1 * 256 + 0
    ld de, wTpBuf
    call PutText
    call TpLockWord
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 0 * 256 + 17
    ld de, TxtTpData
    call PutText
    ld bc, 13 * 256 + 17
    ld de, TxtTpHeat
    call PutText
    jp TpBarsDraw

TpLockWord:
    ld a, $08 | 7
    ld [wTextAttr], a
    ld a, [wTpLock]
    and a
    ld de, TxtTpLock
    jr nz, .p
    ld de, TxtTpNoLock
.p:
    ld bc, 13 * 256 + 0
    jp PutText

; The data bar (cols 4-11, 64 pixels) and the heat bar (cols 17-19, 24).
TpBarsDraw:
    call TpPctNow
    ld b, a                     ; pixels ~ pct * 0.64
    ld c, a
    srl c
    srl c
    sub c
    ld c, b
    srl c
    srl c
    srl c
    sub c
    ld c, b
    swap c
    srl c
    srl c
    ld e, a
    ld a, c
    and $03
    add a, e
    cp 65
    jr c, .ok
    ld a, 64
.ok:
    ld d, a
    ld b, 4
    ld e, 2
.data:
    ld a, d
    cp 8
    jr c, .part
    sub 8
    ld d, a
    ld a, 8
    jr .t
.part:
    ld a, d
    ld d, 0
.t:
    add a, TP_T_BAR
    push bc
    push de
    ld c, 17
    call PutTile
    pop de
    pop bc
    inc b
    ld a, b
    cp 12
    jr c, .data
    ; heat: 24 pixels for 0-255
    ld a, [wTpHeat]
    srl a
    srl a
    srl a
    ld c, a
    srl a
    srl a
    sub c
    cpl
    inc a                       ; heat/8 - heat/32 = 3/32 heat (0-24)
    ld d, a
    ld b, 17
.heat:
    ld a, d
    cp 8
    jr c, .hp
    sub 8
    ld d, a
    ld a, 8
    jr .ht
.hp:
    ld a, d
    ld d, 0
.ht:
    add a, TP_T_BAR
    push bc
    push de
    ld c, 17
    ld e, 3
    call PutTile
    pop de
    pop bc
    inc b
    ld a, b
    cp 20
    jr c, .heat
    ret

; A = the data so far as a percentage of the most a pass can give.
TpPctNow:
    ld a, [wTpPass]
    ld e, a
    ld d, 0
    ld hl, TpUnit
    add hl, de
    ld c, [hl]
    ld a, [wTpData]
    ld l, a
    ld a, [wTpData + 1]
    ld h, a
    ld b, 0
.d:
    ld a, l
    sub c
    ld l, a
    ld a, h
    sbc a, 0
    ld h, a
    jr c, .done
    inc b
    jr .d
.done:
    ld a, b
    cp 101
    ret c
    ld a, 100
    ret

; ---------------------------------------------------------------- LOS and the shift
TpLos:
    ld a, $FF
    ld [wTpPos + 1], a
    ld a, 3
    ld [wTpPhase], a
    xor a
    ld [wTpLock], a
    call TpPctNow
    ld [wTpShowPct], a
    ld b, a
    ld a, [wTpPass]
    ld e, a
    ld d, 0
    ld hl, wTpPct
    add hl, de
    ld [hl], b
    ld hl, ShadowOAM
    call HideFrom
    call TpBarsDraw
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 3 * 256 + 7
    ld de, 14 * 256 + 4
    xor a
    call FillBox
    ld a, $08 | 7
    ld [wTextAttr], a
    ld hl, wTpBuf
    ld de, TxtTpLos
    call TpCat
    ld a, [wTpShowPct]
    call TpPctText
    ld bc, 4 * 256 + 8
    ld de, wTpBuf
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 4 * 256 + 9
    ld de, TxtTpNext
    call PutText
    ld hl, SfxLine
    jp SfxPlay

; A (0-100) as "nn%" at HL, then 0.
TpPctText:
    cp 100
    jr c, .n
    ld a, "1"
    ld [hl+], a
    ld a, "0"
    ld [hl+], a
    ld [hl+], a
    jr .p
.n:
    call DecText
.p:
    ld a, "%"
    ld [hl+], a
    xor a
    ld [hl], a
    ret

TpLosUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    ret z
    ld a, [wTpPass]
    inc a
    cp TP_PASSES
    jr nc, TpShift
    ld [wTpPass], a
    jp TpBrief

; The shift is over: the average of the passes.
TpShift:
    ld a, 4
    ld [wTpPhase], a
    ld hl, wTpPct
    ld b, 5
    ld de, 0
.s:
    ld a, [hl+]
    add a, e
    ld e, a
    ld a, d
    adc a, 0
    ld d, a
    dec b
    jr nz, .s
    ; / 5
    ld b, 0
.div:
    ld a, e
    sub 5
    ld e, a
    ld a, d
    sbc a, 0
    ld d, a
    jr c, .avg
    inc b
    jr .div
.avg:
    ld a, b
    ld [wTpShowPct], a
    xor a
    ld [wTpNewBest], a
    ld a, [TP_SCORE]
    cp b
    jr nc, .nb
    ld a, b
    ld [TP_SCORE], a
    ld a, 1
    ld [wTpNewBest], a
.nb:
    ld hl, TP_SCORE + 1
    inc [hl]
    jr nz, .sv
    inc hl
    inc [hl]
.sv:
    call SaveGame
    ld hl, SfxSolved
    call SfxPlay
    call TpPlot
    call TpBars
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 2 * 256 + 6
    ld de, 16 * 256 + 6
    xor a
    call FillBox
    ld a, $08 | 7
    ld [wTextAttr], a
    ld hl, wTpBuf
    ld de, TxtTpShift
    call TpCat
    ld a, [wTpShowPct]
    call TpPctText
    ld bc, 3 * 256 + 7
    ld de, wTpBuf
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld hl, wTpBuf
    ld de, TxtTpBest
    call TpCat
    ld a, [TP_SCORE]
    call TpPctText
    ld bc, 3 * 256 + 8
    ld de, wTpBuf
    call PutText
    ld a, [wTpNewBest]
    and a
    jr z, .k
    ld a, $08 | 7
    ld [wTextAttr], a
    ld bc, 3 * 256 + 9
    ld de, TxtTpNewBest
    call PutText
.k:
    ld a, $08 | 0
    ld [wTextAttr], a
    ld bc, 3 * 256 + 10
    ld de, TxtTpAgain
    jp PutText

TpShiftUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    xor a
    ld [wTpPass], a
    jp TpBrief
.b:
    ld a, [wJoyPressed]
    and PAD_B
    ret z
    ld a, 1
    ld [wGameExit], a
    ld hl, SfxBack
    jp SfxPlay
