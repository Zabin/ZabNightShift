; menu.asm - bank 1: the ops menu. Up/Down picks a console, A opens it,
; Select changes the sound, B goes back to the title.

DEF MENU_ROW0 EQU 3             ; the first console's row; each takes two

MenuEnter:
    ld hl, $8000
    ld de, MenuTiles
    ld bc, MenuTilesEnd - MenuTiles
    call LoadTiles
    ld hl, $8000 + 127 * 16     ; the pointer sprite
    ld de, MenuArrow
    ld bc, 16
    call MemCopy
    ld de, MenuPals
    xor a
    ld b, 8
    call SetPals
    ld de, MenuObjPal
    ld a, 8
    ld b, 1
    call SetPals
    ld a, $08 | 1
    ld [wTextAttr], a
    ld bc, 1 * 256 + 1
    ld de, TxtOps
    call PutText
    call MenuDrawPage
    call MenuSound
    call MenuShift
    jp MenuPointer

; Row 17: Full Shift and its best time, or the shift just finished.
MenuShift:
    ld a, [wShiftShow]
    and a
    jr z, .idle
    ld a, $08 | 1
    ld [wTextAttr], a
    ld bc, 1 * 256 + 17
    ld de, TxtShiftDone
    call PutText
    ld a, [wShiftSecs]
    ld l, a
    ld a, [wShiftSecs + 1]
    ld h, a
    ld bc, 7 * 256 + 17
    call PutTime
    ld a, [wShiftShow]
    cp 2
    ret nz
    ld bc, 13 * 256 + 17
    ld de, TxtShiftBest
    jp PutText
.idle:
    ld a, $08 | 2
    ld [wTextAttr], a
    ld bc, 1 * 256 + 17
    ld de, TxtShiftStart
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [SHIFT_SAVE + 2]
    ld l, a
    ld a, [SHIFT_SAVE + 3]
    ld h, a
    or l
    ld bc, 13 * 256 + 17
    jp nz, PutTime
    ld de, TxtShiftNone
    jp PutText

; A = the page console A is on; B = its line on the page (0-5).
MenuPageOf:
    ld b, a
    ld c, 0
.l:
    ld a, b
    cp MENU_PAGE
    jr c, .done
    sub MENU_PAGE
    ld b, a
    inc c
    jr .l
.done:
    ld a, c
    ret

; Clear the console lines and draw the page of wMenuSel, with FLOOR p/n.
MenuDrawPage:
    xor a
    ld [wTextAttr], a
    ld bc, 1 * 256 + MENU_ROW0
    ld de, 19 * 256 + MENU_PAGE * 2
    call FillBox
    ld a, [wMenuSel]
    call MenuPageOf
    ld [wTmp + 1], a            ; the page
    ; FLOOR p/n at the top right
    ld a, $08 | 2
    ld [wTextAttr], a
    ld bc, 11 * 256 + 1
    ld de, TxtFloor
    call PutText
    ld a, [wTmp + 1]
    add a, "1" - 32
    ld e, $08 | 1
    ld bc, 17 * 256 + 1
    call PutTile
    ld a, (NUM_CONSOLES + MENU_PAGE - 1) / MENU_PAGE + "0" - 32
    ld e, $08 | 2
    ld bc, 19 * 256 + 1
    call PutTile
    ; the page's consoles
    ld a, [wTmp + 1]
    ld b, a
    xor a
.mul:
    dec b
    bit 7, b
    jr nz, .first
    add a, MENU_PAGE
    jr .mul
.first:
    ld [wTmp + 2], a
    ld c, MENU_PAGE
.each:
    ld a, [wTmp + 2]
    cp NUM_CONSOLES
    ret nc
    push bc
    call MenuDrawItem
    pop bc
    ld hl, wTmp + 2
    inc [hl]
    dec c
    jr nz, .each
    ret

; Draw console A (icon, name, status) in the colours for selected or not.
MenuDrawItem:
    ld [wTmp + 3], a
    call MenuPageOf
    ld a, b
    add a, a
    add a, MENU_ROW0
    ld c, a                     ; row
    ld [wTmp + 4], a
    ; icon: tiles 16 + i*4 .. (2x2)
    ld a, [wTmp + 3]
    add a, a
    add a, a
    add a, 16
    ld [wTmp + 5], a
    call MenuSelAttr            ; E = 3 or 4
    ld b, 2
    ld a, [wTmp + 5]
    push bc
    push de
    call PutTile
    pop de
    pop bc
    inc b
    ld a, [wTmp + 5]
    inc a
    push bc
    push de
    call PutTile
    pop de
    pop bc
    dec b
    inc c
    ld a, [wTmp + 5]
    add a, 2
    push bc
    push de
    call PutTile
    pop de
    pop bc
    inc b
    ld a, [wTmp + 5]
    add a, 3
    call PutTile
    ; name
    ld a, [wTmp + 3]
    call MenuEntry              ; HL = its Consoles entry
    ld a, [hl+]
    ld [wTmp + 6], a            ; bank
    ld e, [hl]
    inc hl
    ld d, [hl]
    ld a, [wTmp + 6]
    and a
    ld a, $08 | 2               ; offline: dim
    jr z, .attr
    ld a, [wTmp + 3]
    ld b, a
    ld a, [wMenuSel]
    cp b
    ld a, $08 | 0
    jr nz, .attr
    ld a, $08 | 1
.attr:
    ld [wTextAttr], a
    ld a, [wTmp + 4]
    ld c, a
    ld b, 5
    call PutText
    ; status
    ld a, $08 | 5               ; status lines: a brighter grey
    ld [wTextAttr], a
    ld a, [wTmp + 6]
    and a
    jr nz, .status
    ld a, $08 | 2
    ld [wTextAttr], a
    ld de, TxtOffline
    jr .put
.status:
    call GameStatus
    ld de, wStatusBuf
.put:
    ld a, [wTmp + 4]
    inc a
    ld c, a
    ld b, 5
    jp PutText

; E = the icon attribute for console wTmp+3 (4 when selected).
MenuSelAttr:
    ld a, [wTmp + 3]
    ld b, a
    ld a, [wMenuSel]
    cp b
    ld e, 3
    ret nz
    inc e
    ret

; HL = the Consoles entry of console A.
MenuEntry:
    ld l, a
    ld h, 0
    ld d, h
    ld e, l
    add hl, hl
    add hl, de                  ; * 3
    ld de, Consoles
    add hl, de
    ret

MenuSound:
    ld a, $08 | 2
    ld [wTextAttr], a
    ld bc, 1 * 256 + 16
    ld de, TxtSelect
    call PutText
    ld a, $08 | 0
    ld [wTextAttr], a
    ld a, [wOptSound]
    and a
    ld de, TxtSndOff
    jr z, .put
    ld a, [wOptMusic]
    and a
    ld de, TxtSndFx
    jr z, .put
    ld de, TxtSndAll
.put:
    ld bc, 9 * 256 + 16
    jp PutText

MenuPointer:
    ld a, [wMenuSel]
    call MenuPageOf
    ld a, b
    add a, a
    add a, MENU_ROW0
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, [wFrame]              ; a gentle nudge
    and 16
    rrca
    rrca
    rrca
    rrca
    add a, 6
    ld c, a
    ld hl, ShadowOAM
    ld d, 127
    ld e, 0
    jp Obj8

MenuUpdate:
    call MenuPointer
    ld a, [wJoyRep]
    and PAD_LEFT | PAD_RIGHT
    jr z, .ud
    ld b, a
    ld a, [wMenuSel]
    ld [wTmp + 7], a
    bit 4, b                    ; right: the next page, same line
    jr z, .left
    add a, MENU_PAGE
    cp NUM_CONSOLES
    jr c, .turned
    sub MENU_PAGE               ; past the end: back to page 1
.wrap:
    cp MENU_PAGE
    jr c, .turned
    sub MENU_PAGE
    jr .wrap
.left:
    cp MENU_PAGE
    jr c, .last
    sub MENU_PAGE
    jr .turned
.last:
    add a, MENU_PAGE * ((NUM_CONSOLES - 1) / MENU_PAGE)
    cp NUM_CONSOLES
    jr c, .turned
    ld a, NUM_CONSOLES - 1
.turned:
    ld [wMenuSel], a
    ld hl, wTmp + 7
    cp [hl]
    ret z
    call MenuDrawPage
    ld hl, SfxMove
    jp SfxPlay
.ud:
    ld a, [wJoyRep]
    and PAD_UP | PAD_DOWN
    jr z, .keys
    ld b, a
    ld a, [wMenuSel]
    ld [wTmp + 7], a            ; the old line
    bit 6, b                    ; up
    jr z, .down
    and a
    jr nz, .up1
    ld a, NUM_CONSOLES
.up1:
    dec a
    jr .moved
.down:
    inc a
    cp NUM_CONSOLES
    jr c, .moved
    xor a
.moved:
    ld [wMenuSel], a
    call MenuPageOf
    ld c, a
    ld a, [wTmp + 7]
    push bc
    call MenuPageOf
    pop bc
    cp c
    jr z, .same
    call MenuDrawPage
    ld hl, SfxMove
    jp SfxPlay
.same:
    ld a, [wTmp + 7]
    call MenuDrawItem
    ld a, [wMenuSel]
    call MenuDrawItem
    ld hl, SfxMove
    jp SfxPlay
.keys:
    ld a, [wJoyPressed]
    bit 2, a                    ; Select: sound and music, sound only, silent
    jr z, .open
    ld a, [wOptSound]
    and a
    jr z, .allon
    ld a, [wOptMusic]
    and a
    jr z, .alloff
    xor a
    ld [wOptMusic], a
    jr .snd
.alloff:
    xor a
    ld [wOptSound], a
    jr .snd
.allon:
    ld a, 1
    ld [wOptSound], a
    ld [wOptMusic], a
.snd:
    call MenuSound
    call SaveGame
    ld hl, SfxMove
    jp SfxPlay
.open:
    ld a, [wJoyPressed]
    bit 3, a                    ; Start: a Full Shift
    jr z, .a
    ld hl, SfxOpen
    call SfxPlay
    jp ShiftBegin
.a:
    and PAD_A
    jr z, .back
    ld a, [wMenuSel]
    call MenuEntry
    ld a, [hl]
    and a
    jr z, .nope
    push af
    ld hl, SfxOpen
    call SfxPlay
    pop af
    jp StartGame
.nope:
    ld hl, SfxNope
    jp SfxPlay
.back:
    ld a, [wJoyPressed]
    and PAD_B
    ret z
    ld hl, SfxBack
    call SfxPlay
    ld a, STATE_TITLE
    jp GoTo
