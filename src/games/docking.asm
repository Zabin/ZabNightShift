; docking.asm - Docking: fly a drifting capsule into the docking box in front
; of a port, slow enough to latch.
;
; List (wDkMode 0): the ten approaches with their best rating; A flies, B menu.
; Flight (wDkMode 1): a held direction fires that way's thruster: the capsule
; gains a little speed that way each frame and burns a unit of fuel. Nothing
; slows it but thrust the other way; some approaches have a current. Dock by
; being wholly inside the dashed box, slower than 5 on both readouts.
; Touching the station or debris crashes; coming into the box much too fast
; bounces off; leaving the screen drifts away. Start pauses.
;
; The physics match tools/docking.py frame for frame: positions and speeds
; are 8.8 fixed point, the same steps in the same order.

    jp DkEnter
    jp DkUpdate
    jp DkStatus

DEF DK_SAVE EQU wScores2 + 368  ; best fuel bar + 1 for each approach (10), docks (2), crashes (2)
DEF R_N EQU 0                   ; the approach record (DkData): solid rectangles
DEF R_RECTS EQU 1               ; 8 x (x0, y0, x1, y1) in pixels
DEF R_DOCK EQU 33               ; the docking box in pixels
DEF R_SX EQU 37
DEF R_SY EQU 38
DEF R_VX EQU 39
DEF R_VY EQU 41
DEF R_CX EQU 43                 ; the current, every 4th frame
DEF R_CY EQU 44
DEF R_FUEL EQU 45
DEF R_PER EQU 47                ; fuel per pixel of the 80-pixel bar
DEF R_ND EQU 48                 ; rectangles to draw: type, x, y, w, h in tiles
DEF R_DRAW EQU 49

SECTION "Docking RAM", WRAM0[$D000]
wDkLv:: ds 96
wDkX:: ds 2                     ; 8.8 pixels
wDkY:: ds 2
wDkVX:: ds 2
wDkVY:: ds 2
wDkFuel:: ds 2
wDkFrame:: ds 1
wDkThr:: ds 1                   ; the thrusters that fired this frame (pad bits)
wDkEnd:: ds 1                   ; 0 flying, 1 docked, 2 crashed, 3 too fast, 4 drifted away
wDkBar:: ds 1
wDkInit:: ds 1
wDkMode:: ds 1
wDkSel:: ds 1
wDkPuz:: ds 1
wDkPause:: ds 1
wDkNewBest:: ds 1
wDkGo:: ds 1                    ; a thruster has fired: the flight is on
wDkT:: ds 8
wDkBuf:: ds 24

SECTION "Docking code", ROMX, BANK[DOCKING_BANK]

; ---------------------------------------------------------------- status
DkStatus:
    call DkDockedCount
    ld c, a
    ld hl, wStatusBuf
    ld de, TxtDkDocked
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
    ld de, TxtDkOf
.c2:
    ld a, [de]
    ld [hl+], a
    inc de
    and a
    jr nz, .c2
    ret

DkDockedCount:
    ld hl, DK_SAVE
    ld b, DK_LEVELS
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
DkEnter:
    ld hl, $8000
    ld de, DkTiles
    ld bc, DkTilesEnd - DkTiles
    call LoadTiles
    ld de, DkPals
    xor a
    ld b, 8
    call SetPals
    ld de, DkObjPals
    ld a, 8
    ld b, 2
    call SetPals
    ld a, [wDkInit]
    and a
    jr nz, .go
    inc a
    ld [wDkInit], a
    call ShiftPuz               ; a Full Shift: straight to its approach
    jr nc, .go
    ld [wDkPuz], a
    ld [wDkSel], a
    ld a, 1
    ld [wDkMode], a
.go:
    ld a, [wDkMode]
    and a
    jp nz, DkFlightEnter
    jp DkListEnter

DkUpdate:
    ld a, [wDkMode]
    and a
    jp z, DkListUpdate
    jp DkFlightUpdate

; Text DE at column B, row C in palette A (A kept).
DkText:
    or $08
    ld [wTextAttr], a
    push af
    call PutText
    pop af
    ret

; HL = the record of approach A.
DkRecord:
    ld l, a
    ld h, 0
    ld a, 96
    call MulHL
    ld de, DkData
    add hl, de
    ret

; DE = approach A's name.
DkName:
    add a, a
    ld e, a
    ld d, 0
    ld hl, DkNames
    add hl, de
    ld a, [hl+]
    ld e, a
    ld d, [hl]
    ret

; DE = the stars text for a best of A (bar + 1, 0 none).
DkStarsText:
    ld de, TxtDkStars0
    and a
    ret z
    dec a
DkStarsOf:
    ld de, TxtDkStars3
    cp 48
    ret nc
    ld de, TxtDkStars2
    cp 24
    ret nc
    ld de, TxtDkStars1
    ret

; ---------------------------------------------------------------- the list
DkListEnter:
    ld hl, ShadowOAM
    call HideFrom
    ld a, 7
    ld bc, 1 * 256 + 1
    ld de, TxtDkTitle
    call DkText
    ld a, 6
    ld bc, 1 * 256 + 14
    ld de, TxtDkHelp1
    call DkText
    ld bc, 1 * 256 + 15
    ld de, TxtDkHelp2
    call DkText
    ld bc, 1 * 256 + 16
    ld de, TxtDkHelp3
    call DkText
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtDkListFoot
    call DkText
    xor a
.each:
    push af
    call DkListItem
    pop af
    inc a
    cp DK_LEVELS
    jr nz, .each
    ret

DkListItem:
    ld [wDkT], a
    add a, 3
    ld [wDkT + 1], a            ; its row
    ; the cursor
    ld a, [wDkSel]
    ld hl, wDkT
    cp [hl]
    ld a, "@" - 32
    jr z, .cur
    xor a
.cur:
    ld e, $08 | 7
    ld b, 1
    push af
    ld a, [wDkT + 1]
    ld c, a
    pop af
    call PutTile
    ld a, [wDkT]
    inc a
    ld hl, wDkBuf
    call Dec2Text
    ld a, [wDkT + 1]
    ld c, a
    ld b, 2
    ld a, 6
    ld de, wDkBuf
    call DkText
    ld a, [wDkT]
    call DkName
    ld a, [wDkT + 1]
    ld c, a
    ld b, 5
    ld a, 5
    call DkText
    ld a, [wDkT]
    ld e, a
    ld d, 0
    ld hl, DK_SAVE
    add hl, de
    ld a, [hl]
    call DkStarsText
    ld a, [wDkT + 1]
    ld c, a
    ld b, 16
    ld a, 7
    jp DkText

DkListUpdate:
    ld a, [wJoyRep]
    and PAD_UP | PAD_DOWN
    jr z, .keys
    ld b, a
    ld a, [wDkSel]
    ld [wDkT + 4], a
    bit 6, b
    jr z, .d
    and a
    jr z, .keys
    dec a
.d:
    bit 7, b
    jr z, .set
    cp DK_LEVELS - 1
    jr nc, .keys
    inc a
.set:
    ld [wDkSel], a
    ld a, [wDkT + 4]
    call DkListItem
    ld a, [wDkSel]
    call DkListItem
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wDkSel]
    ld [wDkPuz], a
    ld a, 1
    ld [wDkMode], a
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

; ---------------------------------------------------------------- a flight
DkFlightEnter:
    ld hl, ShadowOAM
    call HideFrom
    call DkLoad
    call DkDrawSpace
    call DkHud
    call DkSprites
    ret

DkLoad:
    ld a, [wDkPuz]
    call DkRecord
    ld d, h
    ld e, l
    ld hl, wDkLv
    ld bc, 96
    call MemCopy
    xor a
    ld [wDkX], a
    ld [wDkY], a
    ld [wDkFrame], a
    ld [wDkThr], a
    ld [wDkEnd], a
    ld [wDkPause], a
    ld [wDkNewBest], a
    ld [wDkGo], a
    ld a, [wDkLv + R_SX]
    ld [wDkX + 1], a
    ld a, [wDkLv + R_SY]
    ld [wDkY + 1], a
    ld hl, wDkLv + R_VX
    ld de, wDkVX
    ld b, 4
.v:
    ld a, [hl+]
    ld [de], a
    inc de
    dec b
    jr nz, .v
    ld a, [wDkLv + R_FUEL]
    ld [wDkFuel], a
    ld a, [wDkLv + R_FUEL + 1]
    ld [wDkFuel + 1], a
    ret

; The playfield: stars, the station, debris and the docking box.
DkDrawSpace:
    ld c, 1
.row:
    ld b, 0
.col:
    ; a few stars, the same every time
    ld a, b
    add a, a
    add a, a
    add a, a
    sub b                       ; 7x
    ld d, a
    ld a, c
    swap a
    sub c
    sub c
    sub c                       ; 13y
    add a, d
    ld d, a
    ld a, [wDkPuz]
    add a, a
    add a, a
    add a, d
    and 15
    cp 3
    jr c, .star
    xor a
    jr .put
.star:
    add a, DK_T_STAR
.put:
    ld e, 0
    call PutTile
    inc b
    ld a, b
    cp 20
    jr nz, .col
    inc c
    ld a, c
    cp 17
    jr nz, .row
    ; the station and debris
    ld a, [wDkLv + R_ND]
    and a
    jr z, .box
    ld hl, wDkLv + R_DRAW
.draw:
    push af
    ld a, [hl+]
    ld [wDkT], a                ; 1 station, 2 debris
    ld a, [hl+]
    ld [wDkT + 1], a            ; x
    ld a, [hl+]
    inc a
    ld [wDkT + 2], a            ; y (row 0 is the readout)
    ld a, [hl+]
    ld [wDkT + 3], a            ; w
    ld a, [hl+]
    ld [wDkT + 4], a            ; h
    push hl
    call DkDrawRect
    pop hl
    pop af
    dec a
    jr nz, .draw
.box:
    ld a, [wDkLv + R_DOCK]
    srl a
    srl a
    srl a
    ld b, a
    ld a, [wDkLv + R_DOCK + 1]
    srl a
    srl a
    srl a
    ld c, a
    ld e, 3
    ld a, DK_T_CORNER
    call PutTile
    inc b
    ld a, DK_T_CORNER + 1
    call PutTile
    inc c
    ld a, DK_T_CORNER + 3
    call PutTile
    dec b
    ld a, DK_T_CORNER + 2
    jp PutTile

DkDrawRect:
    ld a, [wDkT + 2]
    ld c, a
.row:
    ld a, [wDkT + 1]
    ld b, a
    ld a, [wDkT + 3]
    ld d, a
.col:
    ld a, [wDkT]
    cp 1
    jr nz, .rock
    ld e, 1
    ld a, DK_T_PANEL
    jr .put
.rock:
    ld e, 2
    ld a, b
    add a, c
    and 1
    add a, DK_T_ROCK
.put:
    call PutTile
    inc b
    dec d
    jr nz, .col
    inc c
    ld a, [wDkT + 4]
    dec a
    ld [wDkT + 4], a
    jr nz, .row
    ret

; Row 0: the approach and the fuel bar; row 17: the speed readouts.
DkHud:
    ld a, [wDkPuz]
    inc a
    ld hl, wDkBuf
    call Dec2Text
    ld a, 7
    ld bc, 0 * 256 + 0
    ld de, wDkBuf
    call DkText
    ld a, 6
    ld bc, 3 * 256 + 0
    ld de, TxtDkFuel
    call DkText
    ld e, $08 | 5
    ld a, " " - 32
    ld bc, 2 * 256 + 0
    call PutTile
    ld a, " " - 32
    ld bc, 7 * 256 + 0
    call PutTile
    ld a, " " - 32
    ld bc, 18 * 256 + 0
    call PutTile
    ld a, " " - 32
    ld bc, 19 * 256 + 0
    call PutTile
    call DkBarDraw
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtDkBlank
    call DkText
    ld a, 6
    ld bc, 0 * 256 + 17
    ld de, TxtDkVX
    call DkText
    ld bc, 6 * 256 + 17
    ld de, TxtDkVY
    call DkText
    ld bc, 13 * 256 + 17
    ld de, TxtDkSafe
    call DkText
    jp DkSpeeds

; wDkBar = fuel left in bar pixels (0-80), rounded up.
DkBarCount:
    ld a, [wDkFuel]
    ld l, a
    ld a, [wDkFuel + 1]
    ld h, a
    ld a, [wDkLv + R_PER]
    ld e, a
    ld d, 0
    ld c, 0
.l:
    ld a, h
    or l
    jr z, .done
    inc c
    ld a, c
    cp 80
    jr z, .done
    ld a, l
    sub e
    ld l, a
    ld a, h
    sbc a, d
    ld h, a
    jr nc, .l
.done:
    ld a, c
    ld [wDkBar], a
    ret

DkBarDraw:
    call DkBarCount
    ld b, 8
    ld a, [wDkBar]
    ld d, a
    ; amber when a quarter is left
    cp 20
    ld e, 4
    jr nc, .tile
    ld e, 7
.tile:
    ld a, d
    cp 8
    jr c, .part
    ld a, 8
.part:
    push af
    add a, DK_T_BAR
    ld c, 0
    call PutTile
    pop af
    push af
    ld c, a
    ld a, d
    sub c
    ld d, a
    pop af
    inc b
    ld a, b
    cp 18
    jr nz, .tile
    ret

; The speed readouts: speed / 16 with a sign, green when safe.
DkSpeeds:
    ld a, [wDkVX]
    ld l, a
    ld a, [wDkVX + 1]
    ld h, a
    ld b, 2
    call DkSpeed
    ld a, [wDkVY]
    ld l, a
    ld a, [wDkVY + 1]
    ld h, a
    ld b, 8
; HL as a readout at column B, row 17.
DkSpeed:
    push bc
    ld c, "+"
    bit 7, h
    jr z, .pos
    ; negative: the size, and a minus if it shows
    ld a, l
    cpl
    ld l, a
    ld a, h
    cpl
    ld h, a
    inc hl
    ld c, "-"
.pos:
    ; HL = the size; the palette: safe or not
    ld a, h
    and a
    ld e, 5
    jr nz, .fast
    ld a, l
    cp DK_SAFE + 1
    jr nc, .fast
    ld e, 4
.fast:
    ld a, e
    ld [wDkT + 6], a
    ; size / 16
    ld a, l
    srl h
    rra
    srl h
    rra
    srl h
    rra
    srl h
    rra
    ld l, a
    and a
    jr nz, .sign
    ld c, "+"
.sign:
    ld a, c
    ld [wDkBuf], a
    ld a, l
    ld hl, wDkBuf + 1
    call Dec2Text
    pop bc
    ld c, 17
    ld a, [wDkT + 6]
    ld de, wDkBuf
    jp DkText

; The capsule and its flames.
DkSprites:
    ld hl, ShadowOAM
    ld a, [wDkY + 1]
    ld b, a
    ld a, [wDkX + 1]
    ld c, a
    ld a, [wDkEnd]
    cp 2
    ld d, DK_T_SHIP
    jr c, .ship
    cp 4
    jr z, .ship
    ld d, DK_T_BURST
.ship:
    ld e, 0
    call Obj8
    ld a, [wDkEnd]
    and a
    jr nz, .noflame
    ld a, [wDkThr]
    ld [wDkT + 7], a
    bit 4, a                    ; going right: flame on the left
    jr z, .l
    push bc
    ld a, c
    sub 8
    ld c, a
    ld d, DK_T_FLAME
    ld e, 1
    call Obj8
    pop bc
.l:
    ld a, [wDkT + 7]
    bit 5, a
    jr z, .d
    push bc
    ld a, c
    add a, 8
    ld c, a
    ld d, DK_T_FLAME
    ld e, 1 | OAM_XFLIP
    call Obj8
    pop bc
.d:
    ld a, [wDkT + 7]
    bit 7, a                    ; going down: flame above
    jr z, .u
    push bc
    ld a, b
    sub 8
    ld b, a
    ld d, DK_T_FLAMEV
    ld e, 1
    call Obj8
    pop bc
.u:
    ld a, [wDkT + 7]
    bit 6, a
    jr z, .noflame
    push bc
    ld a, b
    add a, 8
    ld b, a
    ld d, DK_T_FLAMEV
    ld e, 1 | OAM_YFLIP
    call Obj8
    pop bc
.noflame:
    jp HideFrom

; ---------------------------------------------------------------- flying
DkFlightUpdate:
    ld a, [wDkEnd]
    and a
    jp nz, DkEndUpdate
    ld a, [wDkPause]
    and a
    jp nz, DkPauseUpdate
    ld a, [wJoyPressed]
    bit 3, a
    jp nz, DkPauseOpen
    call DkStep
    call DkSprites
    call DkBarDraw
    call DkSpeeds
    ld a, [wDkEnd]
    and a
    ret z
    jp DkFinish

; One frame of physics (the same steps as tools/docking.py). Nothing moves
; until a thruster first fires.
DkStep:
    xor a
    ld [wDkThr], a
    ld a, [wJoyHeld]
    and $F0
    ld [wDkT + 5], a
    ld hl, wDkGo
    or [hl]
    ret z
    ld [hl], 1
    ld a, [wDkT + 5]
    ; the thrusters: right, left, down, up, while there is fuel
    bit 4, a
    jr z, .nr
    ld de, DK_ACC
    ld hl, wDkVX
    ld c, PAD_RIGHT
    call DkThrust
.nr:
    ld a, [wDkT + 5]
    bit 5, a
    jr z, .nl
    ld de, -DK_ACC
    ld hl, wDkVX
    ld c, PAD_LEFT
    call DkThrust
.nl:
    ld a, [wDkT + 5]
    bit 7, a
    jr z, .nd
    ld de, DK_ACC
    ld hl, wDkVY
    ld c, PAD_DOWN
    call DkThrust
.nd:
    ld a, [wDkT + 5]
    bit 6, a
    jr z, .nu
    ld de, -DK_ACC
    ld hl, wDkVY
    ld c, PAD_UP
    call DkThrust
.nu:
    ; the current, every 4th frame
    ld hl, wDkFrame
    inc [hl]
    ld a, [hl]
    and 3
    jr nz, .clamp
    ld a, [wDkLv + R_CX]
    call DkSext
    ld hl, wDkVX
    call DkAddTo
    ld a, [wDkLv + R_CY]
    call DkSext
    ld hl, wDkVY
    call DkAddTo
.clamp:
    ld de, 0
    ld hl, wDkVX
    call DkAddTo
    ld de, 0
    ld hl, wDkVY
    call DkAddTo
    ; move
    ld hl, wDkX
    ld de, wDkVX
    call DkMoveAxis
    ld hl, wDkY
    ld de, wDkVY
    call DkMoveAxis
    ; out of the playfield?
    ld a, [wDkX + 1]
    cp 153
    jp nc, .drift
    ld a, [wDkY + 1]
    cp 8
    jp c, .drift
    cp 129
    jp nc, .drift
    ; touching anything?
    ld a, [wDkLv + R_N]
    and a
    jr z, .dock
    ld b, a
    ld hl, wDkLv + R_RECTS
.rect:
    push hl
    ld a, [wDkX + 1]
    add a, 8
    cp [hl]                     ; x + 8 > x0
    jr c, .miss
    jr z, .miss
    inc hl
    ld a, [wDkY + 1]
    add a, 8
    cp [hl]                     ; y + 8 > y0
    jr c, .miss
    jr z, .miss
    inc hl
    ld a, [wDkX + 1]
    cp [hl]                     ; x < x1
    jr nc, .miss
    inc hl
    ld a, [wDkY + 1]
    cp [hl]                     ; y < y1
    jr nc, .miss
    pop hl
    ld a, 2
    ld [wDkEnd], a
    ret
.miss:
    pop hl
    inc hl
    inc hl
    inc hl
    inc hl
    dec b
    jr nz, .rect
.dock:
    ; wholly in the box?
    ld hl, wDkLv + R_DOCK
    ld a, [wDkX + 1]
    cp [hl]
    ret c
    inc hl
    ld a, [wDkY + 1]
    cp [hl]
    ret c
    inc hl
    ld a, [wDkX + 1]
    add a, 8
    ld c, a
    ld a, [hl]
    cp c
    ret c
    inc hl
    ld a, [wDkY + 1]
    add a, 8
    ld c, a
    ld a, [hl]
    cp c
    ret c
    ; slow enough to latch, or far too fast?
    ld hl, wDkVX
    call DkSize
    ld b, a
    ld hl, wDkVY
    call DkSize
    cp b
    jr nc, .big
    ld a, b
.big:
    ; A = the larger size (capped 255)
    cp DK_SAFE + 1
    jr c, .latch
    cp DK_SAFE + 64 + 1
    ret c
    ld a, 3
    ld [wDkEnd], a
    ret
.latch:
    ld a, 1
    ld [wDkEnd], a
    ret
.drift:
    ld a, 4
    ld [wDkEnd], a
    ret

; Thrust: [HL] += DE if there is fuel (and a unit of fuel burns); C's bit
; goes into wDkThr.
DkThrust:
    ld a, [wDkFuel]
    ld b, a
    ld a, [wDkFuel + 1]
    or b
    ret z
    ld a, [wDkThr]
    or c
    ld [wDkThr], a
    push hl
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    add hl, de
    ld d, h
    ld e, l
    pop hl
    ld [hl], e
    inc hl
    ld [hl], d
    ld hl, wDkFuel
    ld a, [hl]
    sub 1
    ld [hl+], a
    ld a, [hl]
    sbc a, 0
    ld [hl], a
    ret

; DE = A as a signed 16-bit number.
DkSext:
    ld e, a
    ld d, 0
    bit 7, a
    ret z
    dec d
    ret

; [HL] = clamp([HL] + DE).
DkAddTo:
    push hl
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    add hl, de
    call DkClamp
    ld d, h
    ld e, l
    pop hl
    ld [hl], e
    inc hl
    ld [hl], d
    ret

; HL clamped to -DK_VMAX..DK_VMAX.
DkClamp:
    bit 7, h
    jr nz, .neg
    ld a, l
    sub LOW(DK_VMAX + 1)
    ld a, h
    sbc a, HIGH(DK_VMAX + 1)
    ret c
    ld hl, DK_VMAX
    ret
.neg:
    ; below -VMAX when HL + VMAX is still negative
    push hl
    ld de, DK_VMAX
    add hl, de
    bit 7, h
    pop hl
    ret z
    ld hl, -DK_VMAX
    ret

; [HL] (16 bits) += [DE] (16 bits).
DkMoveAxis:
    ld a, [de]
    add a, [hl]
    ld [hl+], a
    inc de
    ld a, [de]
    adc a, [hl]
    ld [hl], a
    ret

; A = the size of the speed at HL (capped 255).
DkSize:
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    bit 7, h
    jr z, .pos
    ld a, l
    cpl
    ld l, a
    ld a, h
    cpl
    ld h, a
    inc hl
.pos:
    ld a, h
    and a
    ld a, l
    ret z
    ld a, 255
    ret

; ---------------------------------------------------------------- the end
DkFinish:
    call DkSprites
    ld a, [wDkEnd]
    cp 1
    jr nz, .lost
    ; docked: the best fuel left, and the count
    ld hl, DK_SAVE + 10
    inc [hl]
    jr nz, .c
    inc hl
    inc [hl]
.c:
    ld a, [wDkPuz]
    ld e, a
    ld d, 0
    ld hl, DK_SAVE
    add hl, de
    ld a, [wDkBar]
    inc a
    cp [hl]
    jr c, .same
    jr z, .same
    ld [hl], a
    ld a, 1
    ld [wDkNewBest], a
.same:
    call SaveGame
    ld hl, SfxSolved
    call SfxPlay
    ld a, 7
    ld bc, 0 * 256 + 0
    ld de, TxtDkWin1
    call DkText
    ld a, [wDkBar]
    call DkStarsOf
    ld a, 7
    ld bc, 9 * 256 + 0
    call DkText
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtDkWin2
    jp DkText
.lost:
    ld hl, DK_SAVE + 12
    inc [hl]
    jr nz, .c2
    inc hl
    inc [hl]
.c2:
    call SaveGame
    ld hl, SfxNope
    call SfxPlay
    ld a, [wDkEnd]
    ld de, TxtDkCrash
    cp 2
    jr z, .t
    ld de, TxtDkFast
    cp 3
    jr z, .t
    ld de, TxtDkDrift
.t:
    ld a, 7
    ld bc, 0 * 256 + 0
    call DkText
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtDkLost2
    jp DkText

DkEndUpdate:
    ld a, [wDkEnd]
    cp 1
    jr nz, .flown
    call ShiftDoneKeys
    ret nz
.flown:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .b
    ld a, [wDkEnd]
    cp 1
    jr nz, .again
    ; docked: the next approach, or the list after the last
    ld a, [wDkPuz]
    inc a
    cp DK_LEVELS
    jr nc, DkToList
    ld [wDkPuz], a
    ld [wDkSel], a
.again:
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxOpen
    jp SfxPlay
.b:
    ld a, [wJoyPressed]
    and PAD_B
    ret z
DkToList:
    xor a
    ld [wDkMode], a
    ld a, 1
    ld [wGameSwap], a
    ld hl, SfxBack
    jp SfxPlay

; ---------------------------------------------------------------- pause
DkPauseOpen:
    ld a, 1
    ld [wDkPause], a
    ld a, 7
    ld bc, 0 * 256 + 0
    ld de, TxtDkPause1
    call DkText
    ld a, 5
    ld bc, 0 * 256 + 17
    ld de, TxtDkPause2
    call DkText
    ld hl, SfxPause
    jp SfxPlay

DkPauseUpdate:
    ld a, [wJoyPressed]
    and PAD_A | PAD_START
    jr z, .sel
    xor a
    ld [wDkPause], a
    jp DkHud
.sel:
    ld a, [wJoyPressed]
    bit 2, a
    jr z, .b
    ld a, 1
    ld [wGameSwap], a           ; fly it again from the start
    ld hl, SfxErase
    jp SfxPlay
.b:
    and PAD_B
    ret z
    jp DkToList
