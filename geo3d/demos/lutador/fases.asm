; SPDX-License-Identifier: MIT
; Copyright (c) 2026 Alex Moncks
; ============================================================================
; fases.asm - the choice of fighters and the way from one fight to the next, in a
; bank of code of its own (at 8000h, where the tables are for the rest).
;
; Behind both is a wallpaper that runs down a line a blank, with the globe, the
; fighters' icons and the portraits' veil standing still over it: every two
; pictures the VDP makes the hidden page again (a copy from the wallpaper, then
; the pieces of the sheet), in the two pages sombra.asm uses during the fights.
; Its 32 colours go from blue to pink and back (telas.py).
; ============================================================================
        include "out/inc/labels.txt"
        org 0x8000
        jp fz_menu
        jp fz_spr
        jp fz_init
        jp fz_fim
        jp caras
        jp adianta
        jp veloc
        jp gira

SHEET:  equ 3                           ; the sheet's lines / 256, in bank 5
ZFIM:   equ 34
NCASAS: equ 13                          ; places in the grid: three rows of four, and one more

; ---------------------------------------------------------------- how fast the Z80 is
; turns of a loop from one blank to the next, 1494 or so at 3.58 MHz
veloc:  ld hl, bcount
        ld a, (hl)
vl_a:   cp (hl)
        jr z, vl_a
        ld b, (hl)
        ld hl, 0
vl_b:   inc hl
        ld a, (bcount)
        cp b
        jr z, vl_b
        ld (0xCF5E), hl                 ; (for the tests)
        ld de, SPEED1
        or a
        sbc hl, de
        jr c, vl_c
        ld a, h
        or a
        jr z, vl_c                      ; less than 18% more: as it is
        add hl, hl                      ; H = the excess / 128, which is 5 at 5.37 MHz
        ld a, h
        inc a
        ld (spl), a
        ld c, a
        add a, a                        ; the voice: 471 / 2 cycles more at 5.37 MHz, 13 turns
        inc a
        ld b, a
        add a, 17
        ld (pcmn), a
        ld a, b
        add a, PCMW
        ld (pcmw), a
        sub PCMI + 3                    ; an interrupt takes the split's wait too
        sub c
        ld (pcmwi), a
        ld hl, isrt
        di
        ld (0xC9CA), hl
        ei
        ret
vl_c:   xor a
        ld (spl), a
        ld a, PCMW
        ld (pcmw), a
        ld a, PCMW - PCMI
        ld (pcmwi), a
        ld a, 17
        ld (pcmn), a
        ret

; ---------------------------------------------------------------- when a screen begins
fz_init: ld a, 1
        ld (mdyn), a
        xor a
        ld (mpic), a
        ld (zt), a
        ld (mvai), a
        ld a, 6                         ; both pages, before the light
        ld (blank), a
        ld a, (mode)
        dec a
        jr nz, mi_1
        ld (arc), a
        ld (fase), a
        ld (cont), a
        ld a, (bcount)
        and 1
        ld (trilha), a
mi_1:                                   ; the portraits' colours, in the sets of the fire and the lights
caras:  ld a, (who1)
        ld c, PS_FX * 16
        call b1
        dw rostop
        ld a, (who2)
        ld c, PS_FOGO * 16
        call b1
        dw rostop
        ret

; ---------------------------------------------------------------- once a picture
fz_menu: ld a, (vrdy)                   ; the voices first, if he skipped the opening
        sub 2
        jr z, mm_0
        ld a, (opl)
mm_0:   ld (mfalta), a
        ld a, (mode)
        dec a
        jp nz, m_mapa
        ld a, (conf1)
        or a
        jr nz, mm_1
        ld ix, f1
        ld de, who1
        ld a, (newd1)
        ld l, a
        ld a, (pads + 2)
        call escolhe
mm_1:   ld a, (aion)
        or a
        jr nz, mm_2
        ld a, (conf2)
        or a
        jr nz, mm_2
        ld ix, f2
        ld de, who2
        ld a, (newd2)
        ld l, a
        ld a, (pads + 6)
        call escolhe
mm_2:   ld ix, f1
        call b1
        dw advance
        ld ix, f2
        call b1
        dw advance
        ld a, (aion)                    ; the computer's comes by itself
        ld hl, conf2
        or (hl)
        ret z
        ld a, (conf1)
        or a
        ret z
        ld hl, mdelay
        dec (hl)
        ret nz
        ld a, (aion)
        ld (arc), a
        or a
        call nz, proxima
        ld a, 3
        ld (modereq), a
        ret
; L = directions, A = blows, DE -> who, IX = the fighter
escolhe:
        or a
        jr z, es_1
        call b1
        dw ch_ok
        ret
es_1:   ld a, l
        and 15
        ret z
        ld bc, 1                        ; B = tries, C = step
        bit 1, a
        jr nz, es_2
        ld c, NCASAS - 1
        bit 0, a
        jr nz, es_2
        ld c, 4
        bit 3, a
        jr nz, es_2
        ld c, NCASAS - 4
es_2:   push de
        ld a, (de)
        ld hl, quem                     ; his place in the grid
es_3:   cp (hl)
        jr z, es_4
        inc hl
        jr es_3
es_4:   ld de, quem
        or a
        sbc hl, de
        ld a, l
        ld b, NCASAS
es_5:   add a, c                        ; the next one that is here
        cp NCASAS
        jr c, es_6
        sub NCASAS
es_6:   ld e, a
        ld d, 0
        ld hl, quem
        add hl, de
        ld d, a
        ld a, (hl)
        inc a
        ld a, d
        jr nz, es_7
        djnz es_5
es_7:   ld a, (hl)
        pop de
        ld h, a
        ld a, (de)
        cp h
        ret z
        ld a, h
        ld (de), a
        ld a, 1
        ld (wclo), a
        call b1                         ; (the colours come with the picture: MN_G)
        dw dress
        ld a, SN_GOLPE
        call b1
        dw sfx
        ret
; the grid, as in the original: who is in each place (0FFh: not here)
quem:   db QUEM0, QUEM1, QUEM2, QUEM3, QUEM4, QUEM5, QUEM6, QUEM7, QUEM8, QUEM9, QUEM10, QUEM11, QUEM12

; ---------------------------------------------------------------- the ladder
; stage, who, and who if that is the player
fases:  db FA0A, FA0B, FA0C, FA1A, FA1B, FA1C, FA2A, FA2B, FA2C, FA3A, FA3B, FA3C
        db FA4A, FA4B, FA4C, FA5A, FA5B, FA5C, FA6A, FA6B, FA6C, FA7A, FA7B, FA7C
        db FA8A, FA8B, FA8C, FA9A, FA9B, FA9C, FA10A, FA10B, FA10C, FA11A, FA11B, FA11C
        db FA12A, FA12B, FA12C, FA13A, FA13B, FA13C, FA14A, FA14B, FA14C, FA15A, FA15B, FA15C
; HL -> the stage A of the ladder
fase_a: ld e, a
        add a, a
        add a, e
        ld e, a
        ld d, 0
        ld hl, fases
        add hl, de
        ld a, (trilha)
        or a
        ret z
        ld e, 24
        add hl, de
        ret
; A = the rival in the stage A
rival:  call fase_a
        inc hl
        ld a, (hl)
        inc a
        jr z, ri_1                      ; the last one: himself
        dec a
        ld d, a
        ld a, (who1)
        cp d
        ld a, d
        ret nz
        inc hl
        ld a, (hl)
        ret
ri_1:   ld a, (who1)
        ret
proxima:
        ld a, (fase)
        call fase_a
        ld a, (hl)
        ld (stage), a
        ld a, (fase)
        call rival
        ld (who2), a
        ret
; the winner's screen: if it is the player, the next fight
adianta:
        call diz
        call quadro
        ld a, (arc)
        or a
        ret z
        ld a, (wins1)
        cp 2
        ret nz
        ld a, 1
        ld (adiant), a
        ld hl, fase
        inc (hl)
        ld a, (hl)
        cp 8
        ret z
        call proxima
        call b1
        dw hurry
        ld a, (who2)
        call b1
        dw place4
        xor a
        ld (ldone), a
        ret
; the winner's picture: the part 13, a page of its own
quadro: push ix
        ld a, (ix + O_WHO)
        push af
        ld l, a
        ld h, 0
        ld d, h
        ld e, l
        add hl, hl
        add hl, hl
        add hl, de                      ; 5 bytes each
        ld de, VITLO
        add hl, de
        ld (segs + 4 * 13 + 1), hl
        ld hl, segs + 4 * 13
        ld (hl), 1
        inc hl
        inc hl
        inc hl
        ld (hl), 0
        xor a
        ld (lidx + 13), a
        ld a, 13
        call b1
        dw need
        pop af
        ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ld d, h
        ld e, l
        add hl, hl
        add hl, de
        ld de, T_VITP
        add hl, de
        ld a, PS_RYU * 16
        call b1
        dw ro_p
        pop ix
        ret
; the background of a round that a Super ends: always the same picture, its 12 colours go round
gira:   ld a, (kot)
        rrca
        ret c
        ld b, a
        ld a, 125
        sub b
gi_1:   sub 28
        jr nc, gi_1
        add a, 28
        ld l, a                         ; x 36
        ld h, 0
        add hl, hl
        add hl, hl
        ld d, h
        ld e, l
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, de
        ld de, MPTURN - 3 * 244
        add hl, de
        ld (opalp), hl
        ld a, 244
        ld (opal1), a
        ld a, 12
        ld (opaln), a
        ld a, MENUBANK
        ld (opal), a
        ret
; what the winner, IX, says: 30 lines of a bit a dot, to the sprites' 4 bits
diz:    ld a, (ix + O_WHO)
        add a, a
        ld b, a
        ld a, (frase)
        add a, b
        add a, a
        ld l, a
        ld h, FRASES >> 8
        call di_9
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a
        push hl
        call di_9
        ld c, (hl)                      ; C = eights of bytes a line
        pop hl
        inc hl
        ld (frp), hl
        ld a, 2                         ; bank 2, line 1472
        ld b, 28
        call wregi
        ld a, 11
        ld b, 14
        call wregi
        ld de, 0x6080                   ; two lines of text, 14 of dots each
        ld b, 28
di_1:   push bc
        push de
        ld a, e
        di
        out (VDP_CTRL), a
        ld a, d
        out (VDP_CTRL), a
        ei
        ld b, c
        ld c, 22                        ; 176 dots
di_2:   push bc
        ld hl, (frp)
        push hl
        ld de, 8
        add hl, de
        ld (frp), hl
        pop hl
        call di_9
        pop bc
        ld e, 8
di_3:   ld a, c
        or a
        jr z, di_4
        push bc
        ld c, (hl)
        inc hl
        call di_5
        pop bc
        dec c
di_4:   dec e
        jr nz, di_3
        djnz di_2
        ld a, c                         ; nothing after them
        or a
        jr z, di_a
        ld b, c
di_b:   push bc
        ld c, 0
        call di_5
        pop bc
        djnz di_b
di_a:   pop hl
        ld bc, 128
        add hl, bc
        ex de, hl
        pop bc
        ld a, b
        cp 15
        jr nz, di_c
        inc d
di_c:   djnz di_1
        ret
di_9:   ld de, dbuf                     ; HL -> 8 bytes of the phrases' bank
        ld a, FRBANK
        call b1
        dw far8
        ret
di_5:   ld b, 4                         ; 8 dots
di_6:   xor a
        rlc c
        jr nc, di_7
        or 0x10
di_7:   rlc c
        jr nc, di_8
        or 0x01
di_8:   out (VDP_DATA), a
        djnz di_6
        ret
; the match is over
fz_fim:  ld a, 1
        ld (champt), a
        ld a, (wins1)
        cp 2
        jr nz, mf_a
        ld a, (fase)
        cp 8
        jr z, mf_b                      ; all of them
        jr mf_c
mf_a:   ld a, 9                         ; lost: again?
        ld (cont), a
        ld a, 60
        ld (contt), a
mf_c:   ld a, 3
        ld (modereq), a
        ret
mf_b:   xor a
        ld (arc), a
        inc a
        ld (modereq), a
        ret

; the map: who comes next, and where
m_mapa: ld ix, f1
        call b1
        dw advance
        call b1
        dw falta
        ld a, 0
        jr z, ma_0
        inc a
ma_0:   ld (mfalta), a
        ld a, (zt)
        or a
        jr z, ma_1
        inc a
        ld (zt), a
        cp ZFIM
        ret nz
        ld a, 4
        ld (modereq), a
        ret
ma_1:   ld a, (cont)
        or a
        jr z, ma_4
        ld hl, mtimer
        ld a, (hl)
        cp 20
        jr c, ma_2
        ld a, (pads + 2)
        or a
        jr z, ma_2
        ld (hl), 0                      ; he goes on
        xor a
        ld (cont), a
        ld a, SN_ACERTO
        call b1
        dw sfx
        ret
ma_2:   ld hl, contt
        dec (hl)
        ret nz
        ld (hl), 60
        ld hl, cont
        dec (hl)
        ret nz
        xor a
        ld (arc), a
        inc a
        ld (modereq), a
        ret
ma_4:   ld a, (mtimer)
        cp 40
        jr nz, ma_5
        ld a, SN_GOLPE                  ; his icon turns up
        call b1
        dw sfx
        ld a, (mtimer)
ma_5:   cp 170
        jr nc, ma_6
        cp 55
        ret c
        ld a, (pads + 2)
        ld hl, mvai
        or (hl)
        ld (hl), a
        ret z
ma_6:   ld hl, mtimer                   ; (it waits here for what is still loading)
        ld a, (hl)
        cp 220
        jr c, ma_7
        ld (hl), 172
ma_7:   ld a, (mfalta)
        or a
        ret nz
        ld a, 1                         ; the light in a Z
        ld (zt), a
        ld hl, MPDARK - 288
        ld (opalp), hl
        ld a, 96
        ld (opal1), a
        ld a, 160
        ld (opaln), a
        ld a, MENUBANK
        ld (opal), a
        ld a, SN_TIRO
        call b1
        dw sfx
        ret

; ---------------------------------------------------------------- what stands behind
fundo:  ld a, (mpic)
        xor 1
        ld (mpic), a
        ld a, SNB * 16 + 5
        ld (snc), a
        ld a, (mshow)
        xor 1
        add a, 2
        ld (snc + 6), a                 ; the hidden page
        ld a, (mpic)
        or a
        jr z, fu_2
        xor a                           ; the wallpaper, 242 lines round and round
        ld (snc + 1), a
        ld (snc + 4), a
        ld (snc + 5), a
        ld (snc + 7), a
        inc a
        ld (snc + 3), a
        ld a, (mscr)
        ld (snc + 2), a
        ld b, a
        ld a, 242
        sub b
        cp 212
        jr c, fu_1
        ld a, 212
fu_1:   ld (snc + 8), a
        push af
        call hmmm
        pop af
        cp 212
        ret nc
        ld (snc + 5), a
        ld b, a
        ld a, 212
        sub b
        ld (snc + 8), a
        xor a
        ld (snc + 2), a
        jp hmmm
fu_2:   ld a, SHEET
        ld (snc + 3), a
        ld hl, pecas_1
        ld a, (mode)
        dec a
        jr z, fu_3
        ld hl, pecas_2
fu_3:   call pecas
        ld a, (mode)
        dec a
        call z, grade
        ld a, (mode)
        dec a
        call nz, escada
        ld a, (mshow)                   ; and it is shown
        xor 1
        ld (mshow), a
        ld hl, mscr
        ld a, (hl)
        sub 2
        jr nc, fu_4
        add a, 242
fu_4:   ld (hl), a
        ld a, (zt)
        or a
        ret nz
        ld hl, mpalt                    ; its colours, twelve times a second
        ld a, (hl)
        inc (hl)
        cp 2
        ret c
        ld a, (opal)
        or a
        ret nz
        ld (hl), a
        ld hl, mpal
        inc (hl)
        ld a, (hl)
        and 127
        cp 64
        jr c, fu_5
        cpl
        and 63
fu_5:   ld l, a                         ; 96 bytes each
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ld d, h
        ld e, l
        add hl, hl
        add hl, de
        ld de, MPRAMP - 288
        add hl, de
        ld (opalp), hl
        ld a, 96
        ld (opal1), a
        ld a, 32
        ld (opaln), a
        ld a, MENUBANK
        ld (opal), a
        ret
; the pieces of the list HL: SX, SY, DX, DY, width, height; a width of 0 ends it
pecas:  ld bc, 4
        add hl, bc
        ld a, (hl)
        or a
        ret z
        sbc hl, bc
        call peca
        jr pecas
; one, through its holes; HL -> the next
peca:   ld bc, 0x9800                   ; LMMM, TIMP
pe_1:   ld (snc + 9), bc
        ld a, (hl)
        inc hl
        ld (snc + 1), a
        ld a, (hl)
        inc hl
        ld (snc + 2), a
        ld a, (hl)
        inc hl
        ld (snc + 4), a
        ld a, (hl)
        inc hl
        ld (snc + 5), a
        ld a, (hl)
        inc hl
        ld (snc + 7), a
        ld a, (hl)
        inc hl
        ld (snc + 8), a
        push hl
        call fila
        pop hl
        ret
; the icon A (12: "?") in colours, or without them (C = 30), to D E = x, y
icone:  ld hl, 0
        cp 12                           ; the last two are elsewhere in the sheet
        jr c, ic_1
        sub 12
        ld hl, 90 * 256 + 212
ic_1:   ld b, a
        add a, a
        add a, a
        add a, b
        add a, a
        add a, a
        add a, b                        ; 21 dots each
        add a, l
        ld (snc + 1), a
        ld a, c
        add a, h
        ld (snc + 2), a
        ld a, d
        ld (snc + 4), a
        ld a, e
        ld (snc + 5), a
        ld a, 21
        ld (snc + 7), a
        ld a, 30
        ld (snc + 8), a
        jp hmmm
grade:  ld a, (aion)                    ; the second player's veil
        or a
        ld hl, veu_2
        call z, pecas
        ld b, 0
gr_1:   push bc
        ld a, b
        call casa
        ld d, b
        ld e, c
        pop bc
        push bc
        ld l, b
        ld h, 0
        push de
        ld de, quem
        add hl, de
        pop de
        ld a, (hl)
        cp 0xFF
        ld c, 8                         ; "?"
        jr z, gr_2
        push de
        ld e, a
        ld d, 0
        ld hl, icones
        add hl, de
        ld c, (hl)
        pop de
gr_2:   ld a, c
        ld c, 0
        call icone
        pop bc
        inc b
        ld a, b
        cp NCASAS
        jr c, gr_1
        ret
; the eight fights: those won, the next, the unknown
escada: ld b, 0
ec_1:   push bc
        ld a, b
        add a, a
        ld l, a
        ld h, 0
        ld de, degraus
        add hl, de
        ld d, (hl)
        inc hl
        ld e, (hl)
        push de
        ld a, (fase)
        cp b
        jr c, ec_3
        ld c, 30
        jr nz, ec_2
        ld c, 0
        ld a, (cont)
        or a
        jr nz, ec_2
        ld a, (mtimer)
        cp 40
        jr c, ec_3
ec_2:   ld a, b
        push bc
        call rival
        pop bc
        ld e, a                         ; -> his icon
        ld d, 0
        ld hl, icones
        add hl, de
        ld a, (hl)
        jr ec_4
ec_3:   ld a, 8
        ld c, 0
ec_4:   pop de
        call icone
        pop bc
        inc b
        ld a, b
        cp 8
        jr c, ec_1
        ld a, (fase)                    ; "NEXT", over the next one
        add a, a
        ld l, a
        ld h, 0
        ld de, degraus
        add hl, de
        ld d, (hl)
        inc hl
        ld e, (hl)
        ld hl, SHNEXT
        ld a, d
        sub 3
        ld b, a
        ld a, e
        sub 7
        ld c, a
        ld de, 28 * 256 + 9
        call rotulo
        ld a, (mtimer)                  ; the place's name
        cp 40
        jr nc, ec_5
        ld a, (cont)
        or a
        ret z
ec_5:   call lugar
        ld a, (hl)
        inc hl
        inc hl
        inc hl
        ld b, (hl)
        inc hl
        ld c, (hl)
        ld l, a
        ld h, SHLOCY
        ld de, 64 * 256 + 9
; the piece at L, H of the sheet, D x E, to B, C
rotulo: ld a, l
        ld (snc + 1), a
        ld a, h
        ld (snc + 2), a
        ld a, b
        ld (snc + 4), a
        ld a, c
        ld (snc + 5), a
        ld a, d
        ld (snc + 7), a
        ld a, e
        ld (snc + 8), a
        ld bc, 0x9800
        ld (snc + 9), bc
        jp fila
; HL -> the stage's place: its name's column in the sheet, mark x, y, name x, y
lugar:  ld a, (stage)
        ld e, a
        add a, a
        add a, a
        add a, e
        ld e, a
        ld d, 0
        ld hl, lugares
        add hl, de
        ret
lugares:
        db 0, 137, 40, 108, 47          ; patio: U.S.A.
        db 0, 141, 43, 112, 50          ; trens
        db 64, 216, 38, 180, 45         ; sonson: JAPAO
        db 64, 216, 38, 180, 45
        db 128, 172, 40, 150, 47        ; coliseu: ITALIA
        db 192, 209, 50, 182, 57        ; buda: TAILANDIA
        db 0, 137, 40, 108, 47          ; rua
        db 0, 137, 40, 108, 47          ; festa
icones: db ICO0, ICO1, ICO2, ICO3, ICO4, ICO5, ICO6, ICO7, ICO8, ICO9, ICO10, ICO11, ICO12
casas:  db CASA0, CASA1, CASA2, CASA3, CASA4, CASA5, CASA6, CASA7, CASA8, CASA9, CASA10, CASA11, CASA12 ; his place in the grid
degraus:
        db 107, 122, 128, 122, 149, 122, 170, 122
        db 149, 152, 170, 152, 191, 152, 212, 152
GX:     equ 86
GY:     equ 108
; the sheet's pieces: the portrait's veil, the globe, the title
pecas_1:
        db 112, 80, 8, 0, 82, 108, 0, 60, 74, 22, 108, 73, 112, 60, 79, 5, 99, 15
        db 0, 0, 0, 0, 0
pecas_2:
        db 112, 80, 8, 0, 82, 108, 0, 60, 118, 14, 108, 73
        db 0, 0, 0, 0, 0
veu_2:  db 112, 80, 174, 0, 82, 108
        db 0, 0, 0, 0, 0

; ---------------------------------------------------------------- sprites
fz_spr:  call fundo
        ld a, (mode)
        dec a
        jp nz, fq_5
        ld a, (aion)
        or a
        jr nz, fq_1
        call retrato                    ; two players: the portraits first, for the 16 a line
        ld hl, 176
        ld a, (who2)
        ld bc, 0 * 256 + 0x10 + PS_FOGO
        call b1
        dw rosto
        ld a, (who2)
        ld bc, 196 * 256 + 212
        call b1
        dw nome
        ld a, (conf2)
        ld c, a
        ld a, (who2)
        ld hl, G_CIANO * 256 + P_CIANO
        ld de, 2 * 256 + 2
        call marca
fq_1:   ld a, (conf1)
        ld c, a
        ld a, (who1)
        ld hl, G_VERM * 256 + P_VERM
        ld de, 2 * 256 + 0
        call marca
        call fq_p1
        ld a, (aion)
        or a
        jr nz, fq_r
        ld ix, f2
        call b1
        dw fighter
        ld ix, f2
        call b1
        dw shadow
        jp sp_2
; the first one's portrait
retrato:
        ld hl, 8
        ld a, (who1)
        ld bc, 0 * 256 + PS_FX
        call b1
        dw rosto
        ret
fq_r:   call retrato
        jp sp_2
fq_p1:  ld a, (who1)
        ld bc, 196 * 256 + 44
        call b1
        dw nome
        ld ix, f1
        call b1
        dw fighter
        ld ix, f1
        call b1
        dw shadow
        ret
; the map's
fq_5:   ld a, (zt)
        or a
        call nz, raio
        ld a, (cont)
        or a
        jr z, fq_6
        ld hl, wd_ct                    ; "CONTINUA?" and the seconds
        call linha
        ld a, (cont)
        ld hl, 172
        ld (wx), hl
        ld hl, 96
        ld (wy), hl
        call b1
        dw digito
        jr fq_7
fq_6:   ld a, (mtimer)                  ; the mark on the globe
        cp 40
        jr c, fq_7
        and 8
        jr z, fq_7
        call lugar
        inc hl
        ld b, (hl)
        inc hl
        ld c, (hl)
        ld de, 4 * 256 + 4
        ld hl, G_VERM * 256 + P_VERM
        call tinta
        call bar
fq_7:   call fq_p1
        jr fq_r
wd_ct:  dw 110, 96
        db 4, 16, 16, 0, 0, G_CONTINUA, P_CONTINUA
; HL = page, pattern of a plain colour, for BAR
tinta:  ld a, h
        ld (rpg), a
        ld a, l
        ld (rpt), a
        ret
; B, C = where the place A of the grid is
casa:   ld bc, (GX + 84) * 256 + GY + 60
        cp NCASAS - 1
        ret z
        ld c, a
        and 3
        ld b, a
        add a, a
        add a, a
        add a, b
        add a, a
        add a, a
        add a, b                        ; 21 dots
        add a, GX
        ld b, a
        ld a, c
        rrca
        rrca
        and 3
        ld c, a
        add a, a
        add a, a
        add a, a
        add a, a
        sub c
        add a, a                        ; 30 lines
        add a, GY
        ld c, a
        ret
; the frame of the fighter A in the grid, D dots thick, E inside; C = 0: it blinks; HL = colour
marca:  push hl
        ld l, a
        ld a, c
        or a
        jr nz, mc_1
        ld a, (mtimer)
        and 8
        jr z, mc_1
        pop hl
        ret
mc_1:   ld a, l
        push de
        ld e, a
        ld d, 0
        ld hl, casas
        add hl, de
        ld a, (hl)
        call casa
        pop hl
        ld a, b
        add a, l
        ld b, a
        ld a, c
        add a, l
        ld c, a
        ld a, 21
        sub l
        sub l
        ld d, a
        ld a, 30
        sub l
        sub l
        ld e, a
        ld a, h
        pop hl
        jp frame4

; the light: along the top, down to the left, along the bottom. ZT = its place, 1-33
raio:   ld hl, G_AZULZ * 256 + P_AZULZ
        call tinta
        ld a, (zt)
        cp 10
        jr c, ra_1
        ld a, 10
ra_1:   call vinte
        ld d, a                         ; the top one, whole from 10 on
        ld bc, 8 * 256 + 58
        ld e, 5
        call bar
        ld a, (zt)
        sub 10
        jr c, ra_c
        jr z, ra_c
        cp 12
        jr c, ra_2
        ld a, 11
ra_2:   ld b, a                         ; the slope: 11 pieces, 14 dots and 10 lines each
        ld hl, 190
        ld (wx), hl
        ld hl, 60
        ld (wy), hl
ra_3:   push bc
        ld hl, (wx)
        push hl
        ld hl, wd_zd
        ld de, wn
        ld bc, 7
        ldir
        call place
        pop hl
        ld de, 0 - 14
        add hl, de
        ld (wx), hl
        ld hl, (wy)
        ld de, 10
        add hl, de
        ld (wy), hl
        pop bc
        djnz ra_3
        ld a, (zt)
        sub 21
        jr c, ra_c
        jr z, ra_c
        cp 11
        jr c, ra_4
        ld a, 10
ra_4:   call vinte
        ld d, a
        ld bc, 48 * 256 + 168
        ld e, 5
        call bar
; its head
ra_c:   ld a, (zt)
        cp 11
        jr nc, ra_5
        call vinte
        ld b, a
        ld c, 58
        jr ra_7
ra_5:   cp 22
        jr nc, ra_6
        sub 10
        ld e, a                         ; 206 - 14 n, 60 + 10 n
        add a, a
        ld d, a
        add a, a
        add a, a
        add a, a
        sub d
        neg
        add a, 200
        ld b, a
        ld a, e
        add a, a
        ld d, a
        add a, a
        add a, a
        add a, d
        add a, 58
        ld c, a
        jr ra_7
ra_6:   sub 21
        cp 11
        ret nc
        call vinte
        add a, 44
        ret c
        ld b, a
        ld c, 168
ra_7:   ld a, b
        cp 236
        ret nc
        push bc
        ld hl, G_BRANCO * 256 + P_BRANCO
        call tinta
        ld de, 12 * 256 + 7
        dec c
        call bar
        pop bc
        ld hl, G_CIANO * 256 + P_CIANO
        call tinta
        ld a, b
        cp 40
        jr c, ra_8
        sub 14
        ld b, a
ra_8:   ld de, 28 * 256 + 5
        jp bar
vinte:  ld e, a
        add a, a
        add a, a
        add a, e
        add a, a
        add a, a
        ret
wd_zd:  db 2, 16, 16, 0, 0, G_ZDIAG, P_ZDIAG
m_end:
        ds 0xC000 - m_end, 0xFF
