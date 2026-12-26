; SPDX-License-Identifier: MIT
; Copyright (c) 2026 Alex Moncks
; ============================================================================
; abertura.asm - what luta.asm adds for the opening and for loading in parts.
;
; The opening is a script (filme.py) of one record a blank: the bitmap and its
; scroll, a stretch of palette, pieces and their places. The clock is the
; number of blanks, so it stays with the music even if a picture is late. Two
; of its scenes are fights: the game itself, played from a list of keys.
;
; VRAM loads by parts (T_SEG), 128 bytes at a time, whenever the program
; waits for the blank; NEED waits for a part that is wanted now.
; ============================================================================
; 128 bytes from HL to the port C, 18 cycles each (o114: 114, a quarter of a block of music)
o128:   db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
o114:   db 0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
        ret

; ---------------------------------------------------------------- loading
; A = pages of the part C not begun yet
left:   ld b, 0
        ld hl, lidx
        add hl, bc
        ld e, (hl)
        ld h, b
        ld l, c
        add hl, hl
        add hl, hl
        ld bc, segs
        add hl, bc
        ld a, (hl)
        sub e
        ret
; 128 bytes of the part A, or of the page already begun (LWAIT: so many times 128 more). Z: it is
; complete. A packed page is unpacked 4 KB at a time to ZBUF, in slices too, and copied from there
lchunk: ld c, a
        ld a, (lbusy)
        or a
        jr nz, xlc_2
        call left                       ; HL -> its entry, E = pages begun
        ret z
        push de
        inc hl
        ld a, (hl)
        inc hl
        ld b, (hl)
        inc hl
        ld c, (hl)                      ; the slot's bank << 4, for a stage
        ld h, b
        ld l, a
        ld d, 0
        add hl, de                      ; 5 bytes each: bank, page of VRAM, address
        add hl, de
        add hl, de
        add hl, de
        add hl, de
        ld de, lbank
        push bc
        ld bc, 5
        ldir
        pop bc
        pop de
        ld hl, lbank + 2
        ld a, (hl)
        add a, c
        ld (hl), a
        dec hl
        ld a, (hl)
        inc a
        jp z, xlc_c
        ld a, (lseg)
        ld (lopen), a
        ld c, a
        ld b, 0
        ld hl, lidx
        add hl, bc
        inc (hl)
        ld hl, (lbank + 3)
        ld (zsrc), hl
        ld hl, ZBUF
        ld (zdst), hl
        ld hl, 0
        ld (lpos), hl
        ld a, 1
        ld (lbusy), a
xlc_2:  ld a, (lbank + 1)
        bit 6, a
        jr z, xlc_7
        ld a, (zdst + 1)                ; packed: is there a block ready?
        cp (ZBUF >> 8) + 16
        jp c, unpack
xlc_7:  ld hl, (lpos)
        ld a, (lbank + 2)
        rrca
        rrca
        rrca
        rrca
        and 15
        ld b, 28
        call wregi
        ld a, (lbank + 2)
        and 15
        ld b, 14
        call wregi
        ld a, l
        di
        out (VDP_CTRL), a
        ld a, h
        or 0x40
        out (VDP_CTRL), a
        ei
        ld c, h
        call lmap
        ld a, (lbank + 1)
        bit 6, a
        ld a, c
        set 7, a                        ; from the ROM,
        jr z, xlc_8
        and 0x0F                        ; or from the buffer
        or ZBUF >> 8
xlc_8:  ld h, a
        ld c, VDP_DATA
        ld a, (lwait)
        or a
        jr z, xlc_3
xlc_4:  call o128
        dec a
        jr nz, xlc_4
xlc_3:  call o128
        ld a, 1
        ld (0x7000), a
        ld a, (lwait)                   ; the new place
        inc a
        rrca
        ld l, a
        and 0x7F
        ld h, a
        ld a, l
        and 0x80
        ld l, a
        ld de, (lpos)
        add hl, de
        ld (lpos), hl
        ld a, l                         ; the next 4 KB?
        or a
        jr nz, xlc_9
        ld a, h
        and 0x0F
        jr nz, xlc_9
        ld de, ZBUF
        ld (zdst), de
xlc_9:  ld a, h
        cp 0x40
        jr nc, xlc_5
        cp 0x14
        jr c, xlc_6
        ld a, (lbank + 1)               ; bit 7: the last 20 lines of a picture, the rest is empty
        rlca
        jr nc, xlc_6
xlc_5:  ld hl, 0
        ld (lpos), hl
        xor a
        ld (lbusy), a
xlc_6:  ld a, 1
        or a
        ret
; the page's bank: ASCII16-X has its bits 8 to 11 in the address
lmap:   ld a, (lbank + 1)
        and 0x0F
        or 0x70
        ld d, a
        ld e, 0
        ld a, (lbank)
        ld (de), a
        ret
; a slice of the block (lzpack.c has the format): 128 bytes, 512 in the menus, or all of it
unpack: call lmap
        ld hl, (zdst)
        ld a, (lwait)
        or a
        ld de, 128
        jr z, xun_1
        ld de, 512
        cp 15
        jr c, xun_1
        ld de, 4096
xun_1:  add hl, de
        ld a, h
        cp (ZBUF >> 8) + 16
        jr c, xun_2
        ld hl, ZBUF + 4096
xun_2:  push ix
        push hl
        pop ix                          ; IX = as far as this slice goes
        ld hl, (zsrc)
        ld de, (zdst)
xun_3:  ld a, (hl)                      ; the token
        ex af, af'
        ld a, (hl)
        inc hl
        and 0x70
        jr z, xun_5
        rrca
        rrca
        rrca
        rrca
        cp 7
        jr nz, xun_4
        add a, (hl)
        inc hl
        jr c, xun_c
xun_4:  ld c, a
        ld b, 0
        ldir
xun_5:  ld a, d
        cp (ZBUF >> 8) + 16
        jr z, xun_e
        ex af, af'
        ld c, (hl)
        inc hl
        ld b, 0xFF
        or a
        jp p, xun_6
        ld b, (hl)
        inc hl
xun_6:  and 15
        add a, 3
        cp 18
        jr nz, xun_7
        add a, (hl)
        inc hl
xun_7:  push hl
        ld h, d
        ld l, e
        add hl, bc
        ld c, a
        ld b, 0
        ldir
        pop hl
        ld a, e
        db 0xDD, 0x95                   ; SUB IXL (z80asm 1.8 takes IXL for IXH, and the other way round)
        ld a, d
        db 0xDD, 0x9C                   ; SBC A, IXH
        jr c, xun_3
        ld a, d                         ; full, but for the token that ends it
        cp (ZBUF >> 8) + 16
        jr z, xun_3
xun_e:  pop ix
        ld (zsrc), hl
        ld (zdst), de
        ld a, 1
        ld (0x7000), a
        or a
        ret
xun_c:  ld c, a                         ; 256 literals or more
        ld b, 1
        ldir
        jr xun_5
; a page that is the same as in the stage's first picture (bank C >> 4): the VDP copies it
xlc_c:  ld a, (qn)
        or a
        jr nz, xlc_w
        in a, (VDP_CTRL)
        rrca
        jr c, xlc_w
        ld a, (lseg)
        ld e, a
        ld d, 0
        ld hl, lidx
        add hl, de
        inc (hl)
        ld hl, queue
        ld (qr), hl
        ld (qw), hl
        push bc
        call qnew
        pop bc
        ld a, (lbank + 2)
        ld b, a
        and 0xF0
        ld d, a
        ld a, c
        rrca
        rrca
        rrca
        rrca
        and 15
        or d
        ld (hl), a                      ; from that bank to this one
        ld a, b
        and 7
        call xlc_r
        ld a, b
        and 15
        call xlc_r
        inc hl
        ld (hl), 0                      ; 256 x 64
        inc hl
        ld (hl), 1
        inc hl
        ld (hl), 64
        ld b, 3
xlc_k:  inc hl
        ld (hl), 0
        djnz xlc_k
        inc hl
        ld (hl), 0xD0                   ; HMMM
        call pump
xlc_w:  ld a, 1                         ; (busy: it is for another time)
        or a
        ret
; X = 0, Y = 64 * A to HL + 1
xlc_r:  inc hl
        ld (hl), 0
        inc hl
        ld (hl), 0
        inc hl
        ld d, a
        rrca
        rrca
        and 0xC0
        ld (hl), a
        inc hl
        ld a, d
        rrca
        rrca
        and 3
        ld (hl), a
        ret

; ---------------------------------------------------------------- the stages
; the stage E goes to the slot A (banks 12-13, or 14-15): its part begins again
toslot: ld d, a
        ld hl, slots
        add a, l
        ld l, a
        ld a, (hl)
        cp e
        ret z
        ld (hl), e
        ld a, e
        push de
        call stload                     ; HL -> its pages
        pop de
        ld a, d
        or a
        ld bc, 0xC0 * 256 + 2
        jr z, xts_1
        ld bc, 0xE0 * 256 + 7
; the part C begins again: count and list from HL, for the bank B >> 4
xts_1:  ld a, (lopen)                   ; (a page of what was there is dropped)
        cp c
        jr nz, xts_2
        xor a
        ld (lbusy), a
xts_2:  xor a
        ld (ldone), a
        push bc
        push hl
        ld b, a
        ld hl, lidx
        add hl, bc
        ld (hl), a
        ld h, b
        ld l, c
        add hl, hl
        add hl, hl
        ld de, segs
        add hl, de
        ex de, hl
        pop hl
        ldi
        ldi
        ldi
        pop bc
        ld a, b
        ld (de), a
        ret
; ---------------------------------------------------------------- the fighters' places
; Only those chosen are here: two, with two banks each (parts 3 and 4). The opening shows four, one
; after the other: there each has one bank (parts 3 to 6), for the poses it shows and no more.
; A = fighter -> Z: C = the part that has him
partof: ld hl, cells
        ld bc, 4 * 256 + 3
xpo_1:  cp (hl)
        ret z
        inc hl
        inc c
        djnz xpo_1
        or a                            ; (C = 7: nowhere)
        inc b
        ret
; the same, and he gets a place if he has none: one that is free, or of the one who does not fight
place4: ld e, a
        call partof
        ret z
        ld hl, cells
        ld bc, 2 * 256 + 3
xpl_1:  ld a, (hl)
        inc a
        jr z, xpl_4
        dec a
        ld d, a
        ld a, (who1)
        cp d
        jr z, xpl_3
        ld a, (who2)
        cp d
        jr nz, xpl_4
xpl_3:  inc hl
        inc c
        djnz xpl_1
        dec hl
        dec c
xpl_4:  ld (hl), e
; the fighter E begins to load to the part C
xpl_5:  ld a, e
        push bc
        call fload
        pop bc
        push bc
        push hl
        ld a, c
        call cbank
        pop hl
        rlca
        rlca
        rlca
        rlca
        ld b, a
        call xts_1
        pop bc
        ret
; HL -> T_FLOAD's entry of the fighter A: pages, list, pages that can wait
fload:  ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        ld de, T_FLOAD
        add hl, de
        ret
; the bank of the part A
cbank:  sub 3
        ld l, a
        ld h, 0
        ld de, cb_t
        add hl, de
        ld a, (hl)
        ret
cb_t:   db 3, 10, 4, 11
; the opening is over: the places are two again, for whole fighters
two:    ld a, (cells)
        ld c, 3
        call xtw_1
        ld a, (cells + 1)
        ld c, 4
        call xtw_1
        ld hl, 0xFFFF
        ld (cells + 2), hl
        ld c, 5
        call xtw_2
        ld c, 6
xtw_2:  ld b, 0                         ; nothing in the part C
        ld hl, lidx
        add hl, bc
        ld (hl), b
        ld a, (lopen)
        cp c
        jr nz, xtw_3
        ld a, b
        ld (lbusy), a
xtw_3:  xor a
        jr xtw_4
xtw_1:  inc a
        ret z
        dec a
        push bc
        call fload
        pop bc
        ld a, (hl)
xtw_4:  ld h, 0                         ; the part C has A pages
        ld l, c
        add hl, hl
        add hl, hl
        ld de, segs
        add hl, de
        ld (hl), a
        xor a
        ld (ldone), a
        ret
; Z: the part C is here, but for what can wait
here:   call spare
        ld d, b
        push bc
        push de
        call left
        pop de
        pop bc
        cp d
        jr c, xhe_1
        ret nz
xhe_1:  ld a, (lbusy)                   ; its last page may still be open
        or a
        ret z
        ld a, (lopen)
        xor c
        jr z, xhe_2
        xor a
        ret
xhe_2:  inc a
        ret
; HL -> what the stage A has to load; Z: nothing (it is part 11)
stload: ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        ld de, T_STAGE
        add hl, de
        ld a, (hl)
        or a
        ret
; the stage under the cursor begins to load
hurry:  ld a, (stage)
        call stload
        ret z
        ld a, (stage)
        ld hl, slots
        cp (hl)
        ret z
        inc hl
        cp (hl)
        ret z
        ld e, a
        xor a
        jp toslot
; the stage of the fight: loaded (its first picture at least), its numbers in RAM
arena:  ld a, (stage)
        call stload
        ld a, 11
        jr z, xar_1
        call hurry
        ld a, (stage)
        ld hl, slots
        ld de, 2 * 256 + 12
        cp (hl)
        jr z, xar_2
        ld de, 7 * 256 + 14
xar_2:  ld a, e
        ld (stbank), a
        ld a, d
        ld (stseg), a
        ld c, a
        call spare
        ld a, c
        call needb
        jr xar_3
xar_1:  call need
xar_3:  ld a, (stage)
        add a, STAGEBANK
        ld (0x7000), a
        ld hl, 0x8000
        ld de, stv
        ld bc, 10
        ldir
        ld hl, 0x8200
        ld de, toff
        ld bc, 4096
        ldir
        ld a, 1
        ld (0x7000), a
        ret
; B = pages of the part C that can wait: of a stage, all but the first picture; of a fighter, the
; poses the opening does not show
spare:  ld a, c
        ld b, 0
        cp 2
        jr z, xsp_1
        cp 7
        jr z, xsp_1
        ret nc
        cp 3
        ret c
        ld a, (demo)                    ; (in the opening they are the only ones of the part)
        or a
        ret nz
        push bc
        ld hl, cells - 3
        add hl, bc
        ld a, (hl)
        inc a
        jr z, xsp_2
        dec a
        call fload
        inc hl
        inc hl
        inc hl
        ld a, (hl)
xsp_2:  pop bc
        ld b, a
        ret
xsp_1:  push bc
        call left
        ld a, (hl)
        pop bc
        sub 8
        ret c
        ld b, a
        ret

; the part A, all of it; NEEDB: but for the last B pages
need:   ld b, 0
needb:  ld c, a
        ld (lseg), a
xnd_1:  push bc
        ld a, (pulo)                    ; he skips the opening: enough
        or a
        jr nz, xnd_3
        ld d, b
        push de
        call left
        pop de
        ld hl, (lpos)
        cp d
        jr z, xnd_5
        jr nc, xnd_2
xnd_5:  ld a, (lbusy)                   ; enough of them; but the open page may be one of these
        or a
        jr z, xnd_3
        ld a, (lopen)
        ld b, a
        ld a, (lseg)
        cp b
        jr nz, xnd_3
xnd_2:  ld a, 1
        ld (lheld), a
        ld a, l                         ; 2 KB at a time where that fits
        and 0x80
        ld e, a
        ld bc, 7 * 256 + 15
        if SEQ
        ld a, (mqon)                    ; 1 KB if there are notes to play, and unpacked by slices
        or a
        jr z, xnd_6
        ld bc, 3 * 256 + 7
xnd_6:
        endif
        ld a, h
        and b
        or e
        ld a, 0
        jr nz, xnd_4
        ld a, c
xnd_4:  ld (lwait), a
        ld a, (lseg)
        call lchunk
        if OPL
        call feed
        endif
        if SEQ
        call qrun                       ; (else a note hangs while a fight loads)
        endif
        ld a, (demo)                    ; the opening listens to the keys here too
        dec a
        jr nz, xnd_7
        call keys
        call toque
xnd_7:  pop bc
        jr xnd_1
xnd_3:  xor a
        ld (lwait), a
        pop bc
        ret
; a little of what is still missing, in the order of the parts
; only while the music has nothing to fetch, and in a fight only if there is still a strip of the
; floor to come: a piece begun just before the blank would cost a picture
bgload: ld a, (ldone)
        or a
        ret nz
        ld a, (opal)                    ; colours wait for the blank: be there on time
        or a
        ret nz
        if OPL
        ld a, (mon)
        or a
        jp z, xbg_0
        ld a, (mrem)
        ld hl, mticks
        or (hl)
        ret nz
xbg_0:
        endif
        ld a, (mode)
        cp 3
        jp nz, xbg_2
        if SEQ
        ld a, (mqk)                     ; notes were set just now: that was enough
        or a
        ret nz
        endif
        ld hl, (sptr)
        dec hl
        ld a, (hl)                      ; the next strip's line: 128 bytes take 16 lines
        cp 184
        ret nc
xbg_2:  xor a                           ; the menus leave most of the time free: 1 KB
        ld (lwait), a
        ld hl, (lpos)
        ld a, (mode)
        cp 3
        jp z, xbg_7
        jp c, xbg_3
        ld a, (orec + 14)               ; and so do the scenes with one figure or none
        cp 2
        jp nc, xbg_7
xbg_3:  ld a, h
        and 3
        ld h, a
        ld a, (curto)
        or h
        or l
        jp nz, xbg_7
        ld a, 7
        ld (lwait), a
xbg_7:  ld a, (lbusy)
        or a
        jp nz, lchunk
        if SEQ
        ld a, (vrdy)                    ; a song's instruments, when songs change: before all the rest
        cp 2
        jp nz, xbg_h
        ld a, (obig)
        or a
        jp z, xbg_h
        call pronta
        jp z, xbg_h
        call oload
        ret nz
xbg_h:
        endif
        ld hl, bg_o1                    ; first what cannot wait, in the order each moment asks for
        ld a, (demo)
        or a
        jp nz, xbg_4
        ld a, (mode)                    ; the menus: first who will fight, what shows and then the rest
        ld hl, bg_o2
        or a
        jp z, xbg_4
        cp 3                            ; a fight: what moves in its stage
        ld a, (stkind)
        jp nz, xbg_c
        or a
        jp z, xbg_c
        ld a, (stseg)
        ld c, a
        call left9
        jp nz, xbg_a
xbg_c:
        if SELE
        ld a, (obig)                    ; their music is not here yet: 16 KB of it, a page, and so on
        ld hl, vrdy
        cp (hl)
        jp z, xbg_f
        jp c, xbg_f
        ld hl, lalt
        inc (hl)
        ld a, (hl)
        cp 33
        jp nc, xbg_g
        call oload
        ret
xbg_g:  ld (hl), 0
xbg_f:
        endif
        ld a, (who1)
        call partof
        call z, here
        jp nz, xbg_a
        ld a, (who2)
        call partof
        call z, here
        jp nz, xbg_a
        ld a, (who1)
        call partof
        call left9
        jp nz, xbg_a
        ld a, (who2)
        call partof
        call left9
        jp nz, xbg_a
        ld a, (arc)                     ; the ladder: the next stage
        or a
        jp z, xbg_i
        call stpart
        call here
        ld a, c
        jp nz, xbg_a
xbg_i:  ld hl, bg_o3
xbg_4:  ld a, (hl)
        inc hl
        cp 0xFF
        jp z, xbg_8
        push hl
        ld c, a
        cp 15
        jp z, xbg_9
        call spare
        ld d, b
        push de
        push bc
        call left
        pop bc
        pop de
        pop hl
        cp d
        jp z, xbg_4
        jp c, xbg_4
        ld a, c
        ld (lseg), a
        jp lchunk
xbg_9:
        if OPL
        call oload
        endif
        pop hl
        if OPL
        ret nz
        endif
        jr xbg_4
xbg_a:  ld a, c
        ld (lseg), a
        jp lchunk
; C = the part of the stage chosen; NZ: none yet
stpart: ld a, (stage)
        ld c, 11
        or a
        ret z
        ld hl, slots
        ld c, 2
        cp (hl)
        ret z
        inc hl
        ld c, 7
        cp (hl)
        ret
; Z: all the next fight needs is here
falta:  ld a, (vrdy)
        cp 2
        ret nz
        ld a, (who1)
        call partof
        ret nz
        ld b, 0
        call whole
        ret nz
        ld a, (who2)
        call partof
        ret nz
        ld b, 0
        call whole
        ret nz
        call stpart
        ret nz
        jp here
left9:  push bc
        call left
        pop bc
        ret
xbg_8:  ld a, (demo)                    ; (the opening's parts can wait for the title)
        or a
        jr nz, xbg_d
        ld a, (mode)
        or a
        jr nz, xbg_e
xbg_d:  ld c, 0                         ; then the rest: the animation of the stages
xbg_1:  ld a, c
        ld (lseg), a
        push bc
        call lchunk
        pop bc
        ret nz
        inc c
        ld a, c
        cp NSEG
        jr c, xbg_1
xbg_e:  ld a, 1                         ; nothing is missing any more
        ld (ldone), a
        ret
bg_o1:  db 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 15, 11, 0xFF       ; (15: the samples of the OPL4)
bg_o2:  db 10, 15, 1, 12, 2, 7, 0, 8, 9, 11, 0xFF           ; the title
bg_o3:  db 10, 1, 12, 2, 15, 11, 0xFF                       ; from the choice of fighters on

        if OPL
; the same for the samples of the OPL4: never inside a block of the music, which owns the address
oload:  ld hl, (oleft)
        ld a, h
        or l
        if SEQ
        jr nz, xol_a
        call onext
        ret z
        ld hl, (oleft)
xol_a:
        else
        ret z
        endif
        ld a, (mrem)
        or a
        jr z, xol_0
        call feed
        or 1
        ret
xol_0:   ld a, (onow)                    ; 128 bytes; 512 where nobody waits for the blank
        or a
        jr nz, xol_3
        ld a, (mode)
        cp 3
        jr c, xol_3
        ld a, (vst)                     ; (the "VS" leaves time)
        or a
        jr nz, xol_3
        ld a, (blank)
        or a
        ld a, 1
        jr z, xol_4
xol_3:  ld a, l
        and 3
        ld a, 1
        jr nz, xol_4
        ld a, 4
xol_4:  ld (dcnt), a
        ld e, a
        ld d, 0
        or a
        sbc hl, de
        ld (oleft), hl
        ld c, 2
        ld a, 0x11
        call wave
        ld hl, owav
        inc c
        ld a, (hl)
        call wave
        inc hl
        inc c
        ld a, (hl)
        call wave
        inc hl
        inc c
        ld a, (hl)
        call wave
        ld a, 6
        out (0x7E), a
        ld a, (obk)
        ld (0x7000), a
        ld hl, (oadr)
        ld c, 0x7F
        ld a, (dcnt)
xol_5:  call o128
        dec a
        jr nz, xol_5
        ld a, 1
        ld (0x7000), a
        bit 6, h
        jr z, xol_1
        ld hl, 0x8000
        ld a, (obk)
        inc a
        ld (obk), a
xol_1:   ld (oadr), hl
        ld c, 2
        ld a, 0x10
        call wave
        ld a, (owav + 2)
        ld l, a
        ld a, (owav + 1)
        ld h, a
        ld a, (dcnt)
        ld de, 128
        dec a
        jr z, xol_6
        ld de, 512
xol_6:  add hl, de
        ld a, (owav)
        jr nc, xol_7
        inc a
        ld (owav), a
xol_7:  ld a, h                         ; after the headers (2005FFh) comes the ring
        cp RINGLO >> 8
        jr nz, xol_2
        ld a, l
        cp RINGLO & 255
        jr nz, xol_2
        ld a, (owav)
        cp 0x20
        jr nz, xol_2
        ld de, NRING * 456
        add hl, de
xol_2:   ld a, h
        ld (owav + 1), a
        ld a, l
        ld (owav + 2), a
        or 1
        ret
needopl: ld a, 1
        ld (onow), a
xnl_1:  call oload
        jr z, xnl_2
        if SEQ
        call qrun
        endif
        jr xnl_1
xnl_2:  xor a
        ld (onow), a
        ret
        endif

; ---------------------------------------------------------------- the opening
        if ABERT
; from its beginning
abre:   xor a
        ld (mute), a
        if OPL
        ld a, 1
        call mstart
        endif
        xor a                           ; the stages of its two fights
        call xab_1
        ld a, 1
        call xab_1
        ld a, SCRBANK
        ld (obank), a
        ld hl, 0x8000
        ld (optr), hl
        ld hl, 0
        ld (didle), hl
        xor a
        ld (opal), a
        inc a
        ld (demo), a
        ld a, (opl)                     ; the opening has its own sounds, if they can be heard
        ld (mute), a
        ld a, 5
        ld (modereq), a
        ld a, (bcount)
        ld (blast), a
        ret
xab_1:  ld c, a                         ; the fight A: two places, and the stage's
        push bc
        add a, a
        ld l, a
        ld h, 0
        ld de, T_DEMO
        add hl, de
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a
        ld a, c
        add a, a
        add a, 3
        ld c, a
        call xab_2
        inc c
        call xab_2
        pop bc
        ld e, (hl)
        ld a, e
        push de
        push hl
        call stload
        pop hl
        pop de
        ret z
        ld a, c
        jp toslot
xab_2:  ld e, (hl)                      ; the fighter (HL) to the part C, only what the opening shows
        inc hl
        push hl
        push bc
        ld b, 0
        ld hl, cells - 3
        add hl, bc
        ld a, (hl)
        cp e
        jr z, xab_3
        ld (hl), e
        push de
        push bc
        call xpl_5
        pop bc
        pop de
xab_3:  ld a, e
        push bc
        call fload
        pop bc
        ld a, (hl)
        inc hl
        inc hl
        inc hl
        sub (hl)
        ld b, a                         ; B = pages of the opening
        push bc
        call xtw_4
        pop bc
        ld a, b
        ld b, 0
        ld hl, lidx
        add hl, bc
        cp (hl)
        jr nc, xab_4
        ld (hl), a                      ; the others will be overwritten
xab_4:  pop bc
        pop hl
        ret
; a blow or the space bar: the title. NZ: so it is
; NZ: a blow or the space bar, now or while it was loading
toque:  ld a, (pads + 2)
        ld hl, pads + 6
        or (hl)
        ld c, a
        ld a, (syshit)
        and 1
        or c
        ld hl, pulo
        or (hl)
        ld (hl), a
        ret
skip:   call toque
        ret z
        xor a
        ld (pulo), a
        ld (demo), a
        ld (mute), a
        ld (opal), a
        inc a
        ld (modereq), a
        if OPL
        call moff
        endif
        or 1
        ret

; one picture of a scene
cena:   call skip
        ret nz
        ld a, (bcount)
        ld hl, blast
        ld b, (hl)
        ld (hl), a
        sub b
        ld b, a
        jr nz, xce_0
        inc b
xce_0:   push bc
        call record
        pop bc
        jr nc, xce_1
        ld b, 1                         ; there was waiting: the clock starts again
        jr xce_0
xce_1:   ld a, (orec + 1)
        or a
        ret nz                          ; a fight begins, or the title: this picture stays
        djnz xce_0
        ld a, (orec + 2)                ; the bitmap, and the bank of the sprites
        ld c, a
        rrca
        rrca
        rrca
        rrca
        and 15
        ld (satb), a
        ld b, a
        ld a, c
        and 15
        ld e, a
        add a, a
        add a, e
        ld e, a
        ld d, 0
        ld hl, T_PLANE
        add hl, de
        ld a, b
        rlca
        rlca
        rlca
        rlca
        or (hl)
        ld (osb), a
        inc hl
        ld de, osr2
        ldi
        ldi
        ld hl, orec + 3
        ld bc, 6
        ldir
        ld a, 2
        ld (hudf), a
        ld hl, satbuf
        ld (satp), hl
        ld a, PIECEBANK
        ld (0x7000), a
        ld a, (orec + 14)
        or a
        jr z, xce_e
        ld b, a
        ld hl, orec + 15
xce_2:   push bc
        ld a, (hl)
        inc hl
        cp 0xFF
        jr nz, xce_3
        ld de, (satp)                   ; a bar: its attributes
        ld bc, 8
        ldir
        ld (satp), de
        jr xce_4
xce_3:   ld de, datt
        ld bc, 5
        ldir
        push hl
        call piece
        pop hl
xce_4:   pop bc
        djnz xce_2
xce_e:   ld a, 1
        ld (0x7000), a
        ld hl, (satp)
        ld (hl), 216
        inc hl
        ld (hl), 0
        inc hl
        ld (satp), hl
        ret

; the piece A at dpx, dpy: a sprite for each of its tiles that is on the screen
piece:  ld l, a
        ld h, 0
        add hl, hl
        ld de, 0x8000
        add hl, de
        ld e, (hl)
        inc hl
        ld d, (hl)
        ex de, hl
        ld a, (hl)
        ld (dmw), a
        inc hl
        ld a, (hl)
        inc hl
        or a
        ret z
        ld (dcnt), a
        ld de, (satp)
xpi_1:   push hl                         ; HL -> dx, dy, size, lines, page, pattern; DE -> the table
        push de
        ld c, (hl)
        ld b, 0
        ld a, (datt)
        bit 4, a
        jr z, xpi_2
        ld a, (dmw)                     ; mirrored: from the other side (width - 16 may be less than 0)
        ld l, a
        ld h, 0
        cp 240
        jr c, xpi_3
        dec h
xpi_3:   or a
        sbc hl, bc
        ld b, h
        ld c, l
xpi_2:   ld hl, (dpx)
        add hl, bc
        ld b, h                         ; BC = x
        ld c, l
        ld de, 15
        add hl, de
        ld a, h
        or a
        jr z, xpi_4
        dec a
        jr nz, xpi_n
        ld a, l
        cp 15
        jr nc, xpi_n
xpi_4:   pop de
        pop hl
        push hl
        inc hl
        push bc
        ld c, (hl)
        ld b, 0
        inc hl
        push hl
        ld hl, (dpy)
        add hl, bc
        ld a, l
        ld (de), a
        inc de
        ld a, h
        and 3
        pop hl
        or (hl)
        ld (de), a
        inc de
        inc hl
        ldi
        ld a, (datt)
        ld (de), a
        inc de
        pop bc
        ld a, c
        ld (de), a
        inc de
        ld a, b
        and 3
        or (hl)
        ld (de), a
        inc de
        inc hl
        ld a, 16
        ld (de), a
        inc de
        ldi
        pop bc
        jr xpi_5
xpi_n:   pop de
        pop hl
        ld bc, 6
        add hl, bc
xpi_5:   ld a, (dcnt)
        dec a
        ld (dcnt), a
        jr nz, xpi_1
        ld (satp), de
        ret

; the next record to orec; a command is obeyed. Carry: it had to wait for something
record: ld a, (obank)
        ld (0x7000), a
        ld hl, (optr)
        ld a, (hl)
        or a
        jr nz, xrc_1
        ld hl, obank
        inc (hl)
        ld hl, 0x8000
        ld (optr), hl
        jr record
xrc_1:   ld c, a
        ld b, 0
        ld de, orec
        ldir
        ld (optr), hl
        ld a, 1
        ld (0x7000), a
        ld a, (orec + 1)
        or a
        jr nz, xrc_c
        ld a, (orec + 9)                ; colours?
        or a
        ret z                           ; (no carry)
        ld hl, orec + 9
        ld de, opal
        ld a, (de)                      ; the last ones were not shown: all of them now
        ld bc, 5
        ldir
        or a
        ret z
        xor a
        ld (opal1), a
        ld (opaln), a
        ret
xrc_c:   dec a
        jr z, xrc_l
        dec a
        jr z, xrc_m
        dec a
        jr z, xrc_f
        ld a, 3                         ; the title: the same picture, in its own place
        ld (demo), a
        ld a, 1
        ld (modereq), a
        xor a
        ld (mute), a
        ret
xrc_l:  ld (lheld), a                   ; parts 0 to n - 1; the last but for so many pages
        ld a, (orec + 2)
        ld b, a
        ld c, 0
xrl_1:  push bc
        push bc
        call spare                      ; a stage: the first picture is enough
        pop de
        ld a, b
        or a
        jr nz, xrl_2
        dec d
        jr nz, xrl_2
        ld a, (orec + 3)
        ld b, a
xrl_2:  ld a, c
        call needb
        pop bc
        inc c
        djnz xrl_1
        ld a, (lheld)
        or a
        jp z, record
        ld a, (bcount)
        ld (blast), a
        scf
        ret
xrc_m:
        if OPL
        call mgo
        endif
        jp record
xrc_f:   ld a, 2                         ; a fight
        ld (demo), a
        ld a, 4
        ld (modereq), a
        ld hl, (orec + 3)
        ld (ddur), hl
        ld a, (orec + 2)
        ld l, a
        ld h, 0
        add hl, hl
        ld de, T_DEMO
        add hl, de
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a
        ld de, who1                     ; who, who, where
        ld bc, 3
        ldir
        ld (dptr), hl
        xor a
        ld (dtime), a
        ld (aion), a
        ld hl, 0
        ld (dpad), hl
        ld (dpad + 2), hl
        ret                             ; (no carry)

; the keys of a fight that plays by itself, instead of the players'
dkeys:  call skip
        ret nz
        xor a                           ; no "ROUND 1"
        ld (introt), a
        ld a, (bcount)
        ld hl, blast
        ld b, (hl)
        ld (hl), a
        sub b
        ld b, a
        ld hl, dtime
        add a, (hl)
        ld (hl), a
        ld e, b
        ld d, 0
        ld hl, (ddur)
        or a
        sbc hl, de
        ld (ddur), hl
        jr z, xdk_e
        jr c, xdk_e
        ld a, (dtime)                   ; the gauges start full
        cp 10
        jr nc, xdk_0
        ld a, NIVEL
        ld (f1 + O_GAUGE), a
        ld (f2 + O_GAUGE), a
xdk_0:
        ld a, (dpad + 1)                ; what was held in the last picture
        ld (pads + 1), a
        ld a, (dpad + 3)
        ld (pads + 5), a
xdk_1:   ld hl, (dptr)
        ld a, (dtime)
        cp (hl)
        jr c, xdk_2
        ld a, (hl)
        inc a
        jr z, xdk_2
        inc hl
        ld de, dpad
        ld bc, 4
        ldir
        ld (dptr), hl
        jr xdk_1
xdk_2:   ld hl, (dpad)
        ex de, hl
        ld c, d
        ld hl, pads
        call pad
        ld hl, (dpad + 2)
        ex de, hl
        ld c, d
        ld hl, pads + 4
        jp pad
xdk_e:   ld a, l                         ; over: the next scene, and what was too much counts there
        ld hl, blast
        add a, (hl)
        ld (hl), a
        ld a, 1
        ld (demo), a
        ld a, 5
        ld (modereq), a
        ret

; the title waits: after 20 seconds, the opening again
idle:   ld hl, (didle)
        inc hl
        ld (didle), hl
        ld de, 1200
        or a
        sbc hl, de
        ret c
        jp abre
        endif

; the colours that wait, right after the blank
paleta: ld (0x7000), a
        ld a, (opal1)
        ld b, 16
        call wregi
        ld a, (opal1)
        ld l, a
        ld h, 0
        ld e, a
        ld d, h
        add hl, hl
        add hl, de
        ld de, (opalp)
        add hl, de
        ex de, hl
        ld a, (opaln)                   ; 3 bytes each; 0 = 256
        ld l, a
        ld h, 0
        ld c, a
        ld b, h
        or a
        jr nz, xpt_1
        inc h
        inc b
xpt_1:   add hl, hl
        add hl, bc
        ex de, hl                       ; HL -> colours, DE = bytes
        ld c, VDP_PAL
xpt_2:   ld a, e
        sub 128
        ld a, d
        sbc a, 0
        jr c, xpt_3
        ld d, a
        ld a, e
        sub 128
        ld e, a
        call o128
        jr xpt_2
xpt_3:   ld b, e
        inc b
        dec b
        jr z, xpt_4
        otir
xpt_4:   xor a
        ld (opal), a
        inc a
        ld (0x7000), a
        ret

        if OPL
; ---------------------------------------------------------------- tracks
moff:
        if SEQ
        ld a, (mqon)
        or a
        call nz, qoff
        endif
        ld c, 0x68                      ; the ring falls silent
        xor a
        ld (mcur), a
        ld (mon), a
        jp wave
; the track A (0 fight 1 opening): the ring full with its first blocks, silent
mstart: ld e, a
        ld a, (opl)
        or a
        ret z
        push de
        call moff
        ld a, (mrem)                    ; (a block half written does not matter any more)
        pop de
        ld a, e
        inc a
        ld (mcur), a
        ld a, e
        add a, a
        add a, e
        add a, a
        add a, a
        ld e, a
        ld d, 0
        ld hl, T_MUS
        add hl, de
        ld de, mbank
        ld bc, 6
        ldir
        ld de, mloop
        ld bc, 6
        ldir
        xor a
        ld (mslot), a
        ld (mrem), a
        ld hl, RINGLO
        ld (maddr), hl
        ld b, NRING
xms_f1:  push bc
        call fopen
        ld a, (mbank)
        ld (0x7000), a
        ld hl, (mptr)
        ld bc, 200 * 256 + 0x7F
        otir
        ld b, 0
        otir
        ld (mptr), hl
        ld a, 1
        ld (0x7000), a
        ld c, 2
        ld a, 0x10
        call wave
        call fclose
        pop bc
        djnz xms_f1
        ret
; it sounds from now on
mgo:    ld a, (opl)
        or a
        ret z
        di
        xor a
        ld (mticks), a
        ld (tseen), a
        inc a
        ld (mon), a
        ei
        ld c, 0x68
        ld a, 0x80
        jp wave
        endif
