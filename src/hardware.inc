; hardware.inc - Game Boy and Game Boy Color registers used by the game.

DEF rP1    EQU $FF00   ; joypad
DEF rDIV   EQU $FF04
DEF rIF    EQU $FF0F
DEF rNR10  EQU $FF10   ; sound channel 1 (sound effects)
DEF rNR11  EQU $FF11
DEF rNR12  EQU $FF12
DEF rNR13  EQU $FF13
DEF rNR14  EQU $FF14
DEF rNR21  EQU $FF16   ; sound channel 2 (melody)
DEF rNR22  EQU $FF17
DEF rNR23  EQU $FF18
DEF rNR24  EQU $FF19
DEF rNR30  EQU $FF1A   ; sound channel 3 (wave: bass)
DEF rNR31  EQU $FF1B
DEF rNR32  EQU $FF1C
DEF rNR33  EQU $FF1D
DEF rNR34  EQU $FF1E
DEF rNR50  EQU $FF24
DEF rNR51  EQU $FF25
DEF rNR52  EQU $FF26
DEF WAVE_RAM EQU $FF30
DEF rLCDC  EQU $FF40
DEF rSTAT  EQU $FF41
DEF rSCY   EQU $FF42
DEF rSCX   EQU $FF43
DEF rLYC   EQU $FF45
DEF rLY    EQU $FF44
DEF rDMA   EQU $FF46
DEF rBGP   EQU $FF47
DEF rOBP0  EQU $FF48
DEF rOBP1  EQU $FF49
DEF rWY    EQU $FF4A
DEF rWX    EQU $FF4B
DEF rKEY1  EQU $FF4D   ; CGB: speed switch
DEF rVBK   EQU $FF4F   ; CGB: VRAM bank (1 = tile attributes)
DEF rHDMA1 EQU $FF51   ; CGB: VRAM DMA source high
DEF rHDMA2 EQU $FF52   ;   source low (16-byte aligned)
DEF rHDMA3 EQU $FF53   ;   destination high (in VRAM)
DEF rHDMA4 EQU $FF54   ;   destination low
DEF rHDMA5 EQU $FF55   ;   length/16 - 1; bit 7 clear = copy now
DEF rBCPS  EQU $FF68   ; CGB: background palette index
DEF rBCPD  EQU $FF69
DEF rOCPS  EQU $FF6A   ; CGB: sprite palette index
DEF rOCPD  EQU $FF6B
DEF rIE    EQU $FFFF

DEF MAP0   EQU $9800   ; the background map every screen uses

; MBC5 cartridge registers
DEF MBC_RAMG  EQU $0000        ; $0A turns save RAM on, $00 off
DEF MBC_ROMB0 EQU $2000        ; switchable ROM bank, low 8 bits
DEF MBC_ROMB1 EQU $3000        ; bit 9 of the ROM bank
DEF MBC_RAMB  EQU $4000        ; save RAM bank

; LCDC: LCD on, tiles at $8000, map $9800, 8x8 sprites, sprites and background on
DEF LCDC_ON EQU %10010011

; sprite attribute bits (Game Boy Color)
DEF OAM_BANK1 EQU %00001000    ; tile from VRAM bank 1
DEF OAM_XFLIP EQU %00100000
DEF OAM_YFLIP EQU %01000000

; Joypad bits after ReadJoypad.
DEF PAD_A      EQU %00000001
DEF PAD_B      EQU %00000010
DEF PAD_SELECT EQU %00000100
DEF PAD_START  EQU %00001000
DEF PAD_RIGHT  EQU %00010000
DEF PAD_LEFT   EQU %00100000
DEF PAD_UP     EQU %01000000
DEF PAD_DOWN   EQU %10000000

DEF rNR41 EQU $FF20             ; noise channel: length
DEF rNR42 EQU $FF21             ;   envelope
DEF rNR43 EQU $FF22             ;   frequency
DEF rNR44 EQU $FF23             ;   trigger
