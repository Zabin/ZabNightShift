; save.asm - the battery save: two copies, each with a checksum.
;
; Copy A at $A000, copy B at $A800: the save block (wSave..wSaveEnd), then
; its sum and the sum's complement. A save writes A, then B, so a power cut
; part-way leaves one whole copy. A load takes A if it checks out, else B;
; failing both, a version 1 save (magic NS1!, the first floor only, copies at
; $A000 and $A200) is brought in and the rest zeroed; else it starts fresh.

DEF SAVE_A EQU $A000
DEF SAVE_B EQU $A800
DEF SAVE_V1_B EQU $A200

SaveGame:
    ld a, $0A
    ld [MBC_RAMG], a
    xor a
    ld [MBC_RAMB], a
    ld hl, SAVE_A
    call .write
    ld hl, SAVE_B
    call .write
    xor a
    ld [MBC_RAMG], a
    ret
.write:
    ld de, wSave
    ld bc, SAVE_LEN
    call MemCopy
    call SaveSum
    ld [hl+], a
    cpl
    ld [hl], a
    ret

; A = the sum of the save block in RAM.
SaveSum:
    push hl
    ld hl, wSave
    ld bc, SAVE_LEN
    ld d, 0
.loop:
    ld a, [hl+]
    add a, d
    ld d, a
    dec bc
    ld a, b
    or c
    jr nz, .loop
    ld a, d
    pop hl
    ret

; A = the sum of SAVE_LEN bytes at HL; HL moves past them.
SramSum:
    ld bc, SAVE_LEN
; A = the sum of BC bytes at HL; HL moves past them.
SramSumBC:
    ld d, 0
.loop:
    ld a, [hl+]
    add a, d
    ld d, a
    dec bc
    ld a, b
    or c
    jr nz, .loop
    ld a, d
    ret

LoadGame:
    ld a, $0A
    ld [MBC_RAMG], a
    xor a
    ld [MBC_RAMB], a
    ld hl, SAVE_A
    call .try
    jr z, .done
    ld hl, SAVE_B
    call .try
    jr z, .done
    ld hl, SAVE_A
    call .try1
    jr z, .moved
    ld hl, SAVE_V1_B
    call .try1
    jr z, .moved
    call NewSave
.done:
    xor a
    ld [MBC_RAMG], a
    ret
.moved:                         ; a version 1 save: keep it, as version 2
    ld a, "2"
    ld [wMagic + 2], a
    call SaveGame
    ld a, $0A
    ld [MBC_RAMG], a
    jr .done
; Z set (and the block loaded) if the copy at HL is good.
.try:
    ld e, "2"
    ld bc, SAVE_LEN
    jr .check
.try1:
    ld e, "1"
    ld bc, SAVE_V1_LEN
.check:
    push bc
    push hl
    ld a, [hl+]                 ; magic
    cp "N"
    jr nz, .bad
    ld a, [hl+]
    cp "S"
    jr nz, .bad
    ld a, [hl+]
    cp e
    jr nz, .bad
    ld a, [hl+]
    cp "!"
    jr nz, .bad
    pop hl
    pop bc
    push bc
    push hl
    call SramSumBC
    ld e, a
    ld a, [hl+]
    cp e
    jr nz, .bad
    ld a, [hl]
    cpl
    cp e
    jr nz, .bad
    ; the copy is good: clear the block, then bring it in
    ld hl, wSave
    ld bc, SAVE_LEN
    xor a
    call MemFill
    pop de
    pop bc
    ld hl, wSave
    call MemCopy
    xor a                       ; Z
    ret
.bad:
    pop hl
    pop bc
    or 1                        ; NZ
    ret

; A fresh save: nothing solved, no unfinished puzzle, sound and music on.
NewSave:
    ld hl, wSave
    ld bc, SAVE_LEN
    xor a
    call MemFill
    ld hl, wMagic
    ld a, 'N'
    ld [hl+], a
    ld a, 'S'
    ld [hl+], a
    ld a, '2'
    ld [hl+], a
    ld a, '!'
    ld [hl], a
    ld a, $FF
    ld [wResId], a
    ld a, 1
    ld [wOptSound], a
    ld [wOptMusic], a
    ret
