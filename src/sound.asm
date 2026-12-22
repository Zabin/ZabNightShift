; sound.asm - tunes on channel 2, sound effects on channel 1, clicks on noise.
;
; A tune is pairs of (semitone above C3, frames); $FF as the note is a rest,
; and $FE ends the tune and starts it again. A sound effect is groups of
; (frames, sweep, envelope, semitone) ending with 0 (see tools/build.py).

SoundInit:
    ld a, $80
    ldh [rNR52], a              ; sound on
    ld a, $77
    ldh [rNR50], a
    ld a, $FF
    ldh [rNR51], a
    ld a, $80
    ldh [rNR21], a              ; tunes: 50% duty
    ldh [rNR11], a
    xor a
    ld [wSfxPtrHi], a
    ld [wMusOn], a
    ret

; Start the tune at HL (in bank 0), unless music is turned off.
MusicPlay:
    ld a, [wOptMusic]
    and a
    ret z
    ld a, l
    ld [wMusPtr], a
    ld [wMusStart], a
    ld a, h
    ld [wMusPtr + 1], a
    ld [wMusStart + 1], a
    ld a, 1
    ld [wMusTimer], a
    ld [wMusOn], a
    ret

MusicStop:
    xor a
    ld [wMusOn], a
    ldh [rNR22], a              ; silence channel 2
    ld a, $80
    ldh [rNR24], a
    ret

MusicTick:
    ld a, [wMusOn]
    and a
    ret z
    ld hl, wMusTimer
    dec [hl]
    ret nz
    ld a, [wMusPtr]
    ld l, a
    ld a, [wMusPtr + 1]
    ld h, a
    ld a, [hl]
    cp $FE
    jr nz, .note
    ld a, [wMusStart]
    ld l, a
    ld a, [wMusStart + 1]
    ld h, a
    ld a, [hl]
.note:
    inc hl
    ld b, a
    ld a, [hl+]
    ld [wMusTimer], a
    ld a, l
    ld [wMusPtr], a
    ld a, h
    ld [wMusPtr + 1], a
    ld a, b
    cp $FF
    ret z
    call NoteRegs
    ld a, $52                   ; soft, fading
    ldh [rNR22], a
    ld a, e
    ldh [rNR23], a
    ld a, d
    or $80
    ldh [rNR24], a
    ret

; Semitone A -> frequency register value in D (high 3 bits) and E.
NoteRegs:
    push hl
    add a, a
    ld e, a
    ld d, 0
    ld hl, NoteFreq
    add hl, de
    ld a, [hl+]
    ld e, a
    ld d, [hl]
    pop hl
    ret

; Start the sound effect at HL (in bank 0), unless sound is turned off.
SfxPlay:
    ld a, [wOptSound]
    and a
    ret z
    ld a, l
    ld [wSfxPtrLo], a
    ld a, h
    ld [wSfxPtrHi], a
    ld a, 1
    ld [wSfxTimer], a
    ret

; A "pop" whose pitch is semitone A: a high blip, then a falling note.
SfxNote:
    ld hl, wSfxBuf
    ld b, a
    ld a, 3
    ld [hl+], a
    xor a
    ld [hl+], a
    ld a, $C1
    ld [hl+], a
    ld a, b
    add a, 12
    ld [hl+], a
    ld a, 8
    ld [hl+], a
    ld a, $15
    ld [hl+], a
    ld a, $A2
    ld [hl+], a
    ld a, b
    ld [hl+], a
    xor a
    ld [hl], a
    ld hl, wSfxBuf
    jr SfxPlay

SfxTick:
    ld a, [wSfxPtrHi]
    and a
    ret z
    ld hl, wSfxTimer
    dec [hl]
    ret nz
    ld a, [wSfxPtrLo]
    ld l, a
    ld a, [wSfxPtrHi]
    ld h, a
    ld a, [hl+]
    and a
    jr nz, .play
    ld [wSfxPtrHi], a
    ret
.play:
    ld [wSfxTimer], a
    ld a, [hl+]
    ldh [rNR10], a
    ld a, $80
    ldh [rNR11], a
    ld a, [hl+]
    ldh [rNR12], a
    ld a, [hl+]
    push hl
    call NoteRegs
    pop hl
    ld a, e
    ldh [rNR13], a
    ld a, d
    or $80
    ldh [rNR14], a
    ld a, l
    ld [wSfxPtrLo], a
    ld a, h
    ld [wSfxPtrHi], a
    ret

; A click on the noise channel: A = its NR43 value (lower = higher pitch).
SfxDrum:
    ld b, a
    ld a, [wOptSound]
    and a
    ret z
    ld a, b
    ldh [rNR43], a
    xor a
    ldh [rNR41], a
    ld a, $81                   ; soft, very quick fade
    ldh [rNR42], a
    ld a, $80
    ldh [rNR44], a
    ret
