; title.asm - bank 1: the title. A satellite crosses the sky; Start or A opens the ops menu.

DEF TITLE_SAT_Y EQU 76

TitleEnter:
    ld hl, $8000
    ld de, TitleTiles
    ld bc, TitleTilesEnd - TitleTiles
    call LoadTiles
    ld hl, wMapT
    ld de, TitleMap
    ld bc, 32 * 18 * 2
    call MemCopy
    ld de, TitlePals
    xor a
    ld b, 8
    call SetPals
    ld de, TitleObjPal
    ld a, 8
    ld b, 1
    call SetPals
    xor a
    ld [wTmp + 2], a            ; the satellite's x
    ld hl, TuneTitle
    jp MusicPlay

TitleUpdate:
    ; the satellite drifts across, one pixel every 3 frames
    ld a, [wFrame]
    ld b, 3
.mod:
    sub b
    jr nc, .mod
    add a, b
    jr nz, .draw
    ld hl, wTmp + 2
    inc [hl]
    ld a, [hl]
    cp 176
    jr c, .draw
    xor a
    ld [hl], a
.draw:
    ld a, [wTmp + 2]
    ld c, a
    sub 88                      ; a shallow arc: y = 18 + (x-88)^2 / 512
    jr nc, .pos
    cpl
    inc a
.pos:
    ld e, a
    ld d, 0
    ld h, d
    ld l, e
    call Mul8                   ; HL = E * E
    ld a, h
    srl a
    add a, 18
    ld b, a
    ld hl, ShadowOAM
    ld d, T_TITLE_SAT
    ld e, 0
    call Obj8
    ; "PRESS START" blinks
    ld a, [wFrame]
    and 32
    ld hl, wPalTarget + 5 * 8 + 6
    jr z, .on
    ld a, LOW(NAVY_RGB)
    ld [hl+], a
    ld [hl], HIGH(NAVY_RGB)
    jr .pal
.on:
    ld a, LOW(AMBER_RGB)
    ld [hl+], a
    ld [hl], HIGH(AMBER_RGB)
.pal:
    ld a, [wFrame]
    and 31
    jr nz, .keys
    ld a, 1
    ld [wPalDirty], a
.keys:
    ld a, [wJoyPressed]
    and PAD_START | PAD_A
    ret z
    call MusicStop
    ld hl, SfxOpen
    call SfxPlay
    ld a, STATE_MENU
    jp GoTo

; HL = E * L (8 x 8 bits).
Mul8:
    ld h, 0
    ld d, h
    ld a, l
    ld hl, 0
    ld b, 8
.loop:
    add hl, hl
    rla
    jr nc, .skip
    add hl, de
.skip:
    dec b
    jr nz, .loop
    ret
