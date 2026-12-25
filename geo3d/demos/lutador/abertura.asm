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
; 128 bytes from HL to the port C, 18 cycles each
o128:   call o64
o64:    db 0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3,0xED,0xA3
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
        ld bc, T_SEG
        add hl, bc
        ld a, (hl)
        sub e
        ret
; 128 bytes of the part A, or of the page already begun (2 KB if LWAIT). Z: it is complete
lchunk: ld hl, (lpos)
        ld c, a
        ld a, h
        or l
        jr nz, xlc_2
        call left                       ; HL -> its entry, E = pages begun
        ret z
        push de
        inc hl
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a
        ld d, 0
        add hl, de
        add hl, de
        add hl, de
        ld de, lbank
        ldi
        ldi
        ldi
        pop de
        ld a, (lseg)
        ld (lopen), a
        ld c, a
        ld b, 0
        ld hl, lidx
        add hl, bc
        inc (hl)
        ld hl, 0
xlc_2:  ld a, (lbank + 2)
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
        ld a, (lbank + 1)               ; ASCII16-X: bits 8 to 11 of the bank in the address
        or 0x70
        ld d, a
        ld e, 0
        ld a, (lbank)
        ld (de), a
        set 7, h
        ld c, VDP_DATA
        ld a, (lwait)
        or a
        jr z, xlc_3
        ld a, 15
xlc_4:  call o128
        dec a
        jr nz, xlc_4
xlc_3:  call o128
        ld a, 1
        ld (0x7000), a
        ld a, h                         ; C000h, the end of the page, is 0
        and 0x3F
        ld h, a
        ld (lpos), hl
        ld a, 1
        or a
        ret
; the part A, all of it; NEEDB: but for the last B pages
need:   ld b, 0
needb:  ld c, a
        ld (lseg), a
xnd_1:  push bc
        ld d, b
        push de
        call left
        pop de
        ld hl, (lpos)
        cp d
        jr z, xnd_5
        jr nc, xnd_2
xnd_5:  ld a, h                         ; enough of them; but the open page may be one of these
        or l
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
        ld a, h
        and 7
        or e
        ld a, 0
        jr nz, xnd_4
        inc a
xnd_4:  ld (lwait), a
        ld a, (lseg)
        call lchunk
        if OPL
        call feed
        endif
        pop bc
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
        jr z, xbg_0
        ld a, (mrem)
        ld hl, mticks
        or (hl)
        ret nz
xbg_0:
        endif
        ld a, (mode)
        cp 3
        jr nz, xbg_2
        ld hl, (sptr)
        dec hl
        ld a, (hl)                      ; the next strip's line: 128 bytes take 16 lines
        cp 184
        ret nc
xbg_2:  ld c, 0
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
        if OPL
; the same for the samples of the OPL4: never inside a block of the music, which owns the address
oload:  ld hl, (oleft)
        ld a, h
        or l
        jp z, xbg_f
        ld a, (mrem)
        or a
        jr z, xol_0
        call feed
        or 1
        ret
xol_0:   dec hl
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
        call o128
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
        ld de, 128
        add hl, de
        ld a, (owav)
        adc a, 0
        ld (owav), a
        ld a, h                         ; after the headers (2005FFh) comes the ring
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
needopl: call oload
        ret z
        jr needopl
        endif
xbg_f:  ld a, 1                         ; nothing is missing any more
        ld (ldone), a
        xor a
        ret

; ---------------------------------------------------------------- the opening
        if ABERT
; from its beginning
abre:   xor a
        ld (mute), a
        if OPL
        ld a, 1
        call mstart
        endif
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
; a blow or the space bar: the title. NZ: so it is
skip:   ld a, (pads + 2)
        ld hl, pads + 6
        or (hl)
        ld c, a
        ld a, (syshit)
        and 1
        or c
        ret z
        xor a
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
        ld (hudd), a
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
        dec b
        ld a, c
        jr nz, xrl_2
        ld a, (orec + 3)
        ld b, a
        ld a, c
        call needb
        jr xrl_3
xrl_2:  call need
xrl_3:  pop bc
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
        ld a, GAUGEMAX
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
moff:   ld c, 0x68                      ; the ring falls silent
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
