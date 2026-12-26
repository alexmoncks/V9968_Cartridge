; SPDX-License-Identifier: MIT
; Copyright (c) 2026 Alex Moncks
; ============================================================================
; patio.asm - a railway yard with parallax: seven depths, two trains that go by, and a
; platform whose scroll changes every few lines. SCREEN 8 on a V9968 with 4 MB;
; ASCII16 MegaROM made by montar.py.
;
; VRAM banks 0 and 2: the layers and the trains (sources). Bank 1: what the screen shows,
; 512 dots wide: lines 0 to HZ-1 hold two places, 256 dots each, one on show and one being
; drawn; lines HZ to 211 hold the platform, which never changes.
; ROM bank 0 code, 1 tables, 2-5 the platform's scroll for each place of the camera (128
; bytes each: R#26, R#27, line of the next interrupt; 4-5 with wide strips, for a turbo R
; whose V9968 is at 98h: there each access waits 8 us), 6-13 the commands that draw the
; layers for each place of the camera (512 bytes each, cut to the screen), 14 on the
; VRAM's pages. Only the trains' commands are worked out here.
; z80asm reads names that start with A_, L_ and the like as registers: not here.
; ============================================================================
        include "out/equ.asm"
VDP_DATA:   equ PORT_BASE
VDP_CTRL:   equ PORT_BASE + 1
VDP_PAL:    equ PORT_BASE + 2
VDP_IND:    equ PORT_BASE + 3
VDP_PORT4:  equ PORT_BASE + 4
SPEED1:     equ 1600                    ; turns of VELOC's loop: 1494 at 3.58 MHz, 2260 at 5.37
; RAM
frame:      equ 0xC001                  ; 2: pictures shown
late:       equ 0xC003                  ; 2: blanks without a new picture
ready:      equ 0xC005
shown:      equ 0xC006                  ; the place on show, 0 or 1, and its camera
camsh:      equ 0xC007
hid:        equ 0xC008                  ; the hidden one's
cam:        equ 0xC009
vel:        equ 0xC00A                  ; the camera's speed when the keys move it, in quarters
auto:       equ 0xC00B
sptr:       equ 0xC00C                  ; 2
bcount:     equ 0xC00E
spl:        equ 0xC00F
gw:         equ 0xC011                  ; 2: where PIECE writes
turn:       equ 0xC015                  ; 2: blanks, for the camera and the distant train
keyold:     equ 0xC018
secs:       equ 0xC019                  ; blanks since the last count
count:      equ 0xC01A                  ; pictures since then
fps:        equ 0xC01B
speed:      equ 0xC01C                  ; 2: VELOC's count
my_slot:    equ 0xC01E
bdst:       equ 0xC01F                  ; the command being made: banks, operation, line, height
obj:        equ 0xC030                  ; 3 x 2: 0, the distant train's place, the near one's
camf:       equ 0xC036                  ; quarters of a dot
nxt:        equ 0xC038                  ; 2
want:       equ 0xC037                  ; the speed that the keys ask for
bop:        equ 0xC020
py:         equ 0xC021
ph:         equ 0xC022
pw:         equ 0xC023                  ; 2
psx:        equ 0xC025
psy:        equ 0xC026                  ; 2
drawn:      equ 0xC028                  ; the figures in the panel
pause:      equ 0xC029
slow:       equ 0xC02A                  ; 0, or 2: the ROM banks with wide strips
group1:     equ 0xC100                  ; the commands of the distant train, and of the near one
group2:     equ 0xC140
one:        equ 0xC0E0                  ; a command by itself
sched:      equ 0xC600                  ; 2 x 128: the platform's scroll, for each place
offs:       equ 0xD000                  ; each layer's offsets, 256 for each
sine:       equ 0xD800                  ; 512: the camera's own way
im2tab:     equ 0xC800

        org 0x4000
        db "AB"
        dw init, 0, 0, 0
        ds 6, 0
        db "ROM_AS16"
        include "mapper_tag_ascii16.asm"
init:   di
        ld sp, 0xF1C0
        ld hl, 0xC000
        ld de, 0xC001
        ld bc, 0x1FFF
        ld (hl), 0
        ldir
        call 0x0138                     ; page 2 -> the slot of page 1
        rrca
        rrca
        and 3
        ld c, a
        ld b, 0
        ld hl, 0xFCC1
        add hl, bc
        ld a, (hl)
        and 0x80
        or c
        ld c, a
        inc hl
        inc hl
        inc hl
        inc hl
        ld a, (hl)
        and 0x0C
        or c
        ld (my_slot), a
        ld h, 0x80
        call 0x0024
        di
        ld a, 1
        ld (0x7000), a
        call vdp_init
        ld hl, T_OFF
        ld de, offs
        ld bc, 256 * NLAYER
        ldir
        ld hl, T_SINE
        ld de, sine
        ld bc, 512
        ldir
        call upload
        ld hl, im2tab                   ; IM 2: any vector -> C9C9h
        ld de, im2tab + 1
        ld bc, 256
        ld (hl), 0xC9
        ldir
        ld a, 0xC3
        ld (0xC9C9), a
        ld hl, isr
        ld (0xC9CA), hl
        ld a, 0xC8
        ld i, a
        im 2
        if PORT_BASE == 0x88
        ld a, (0xF3E0)                  ; the MSX's own VDP: no interrupts
        and 0xDF
        out (0x99), a
        ld a, 0x81
        out (0x99), a
        in a, (0x99)
        endif
        ld a, 128
        ld (cam), a
        ld (camsh), a
        ld a, 1
        ld (auto), a
        ld hl, FAR0
        ld (obj + 2), hl
        ld hl, NEAR0
        ld (obj + 4), hl
        ld a, 0xFF
        ld (drawn), a
        ld a, 0x20                      ; dark, blank interrupts
        ld b, 1
        call wreg
        ld a, 2
        ld b, 15
        call wreg
        ei
        call veloc
        ld a, 0x1E                      ; from now on, line interrupts too
        ld b, 0
        call wregi
        call panel                      ; the speed, which does not change
        call picture
        call picture
        ld a, 0x60                      ; light
        ld b, 1
        call wregi
main:   call picture
        jr main

; ---------------------------------------------------------------- a picture
picture:
        ld a, (ready)                   ; the last one is on show?
        or a
        jr nz, picture
        ld a, (shown)
        xor 1
        ld (hid), a
        call keys
        call move
        call figures
        ld a, (cam)                     ; the platform's scroll, out of the way of the ROM banks
        ld b, a
        rlca
        and 1
        add a, 2
        ld hl, slow
        add a, (hl)
        ld (0x7000), a
        ld a, b
        and 127
        rrca
        ld l, a
        and 0x3F
        or 0x80
        ld h, a
        ld a, l
        and 0x80
        ld l, a
        ld a, (hid)
        rrca
        ld e, a
        ld d, sched >> 8
        ld bc, NSCR
        ldir
        ld a, (cam)                     ; the commands for this place, from the back to the front
        ld b, a
        rlca
        rlca
        rlca
        and 7
        add a, 6
        ld (0x7000), a
        ld a, b
        and 31
        add a, a
        or 0x80
        ld h, a
        ld l, 0
        call send
pi_2:   in a, (VDP_CTRL)                ; the last command is over
        rrca
        jr c, pi_2
        ld a, 1
        ld (ready), a
        ret

; commands from HL on: bank byte, R#32 to R#46. F0h: work out the trains' (the VDP has a long
; copy to do); F1h, F2h: they go here; FFh: the end
send:   ld a, (hl)
        cp 0xF0
        jr nc, se_m
        ld b, a
se_1:   in a, (VDP_CTRL)
        rrca
        jr c, se_1
        ld a, b
        ld c, VDP_IND
        di                              ; (a late split shows a wrong line: 8 us at most each time)
        out (VDP_CTRL), a
        ld a, 0x80 + 30
        out (VDP_CTRL), a
        ei
        ld a, 32
        di
        out (VDP_CTRL), a
        ld a, 0x80 + 17
        out (VDP_CTRL), a
        ei
        inc hl
        outi
        outi
        outi
        outi
        outi
        outi
        outi
        ld a, (hid)                     ; the second place is 256 lines below
        out (VDP_IND), a
        inc hl
        outi
        outi
        outi
        outi
        outi
        outi
        outi
        jr send
se_m:   inc hl
        cp 0xFF
        ret z
        push hl
        cp 0xF0
        jr z, se_2
        ld hl, group1
        cp 0xF1
        jr z, se_3
        ld hl, group2
se_3:   call send
        pop hl
        jr send
se_2:   ld hl, group1
        ld (gw), hl
        ld hl, lista1
        call trains
        ld hl, group2
        ld (gw), hl
        ld hl, lista2
        call trains
        pop hl
        jr send
; what moves by itself: HL = its list
trains: ld a, (hl)                      ; the layer (bits 0-3), and which of the two (4-5)
        cp 0xFF
        jr nz, tr_1
        ld hl, (gw)
        ld (hl), a
        ret
tr_1:   inc hl
        ld e, (hl)                      ; its place there
        inc hl
        ld d, (hl)
        inc hl
        ld (nxt), hl
        ld b, a
        and 15
        add a, offs >> 8
        ld h, a
        ld a, (cam)
        ld l, a
        ld c, (hl)
        ld a, b
        rrca
        rrca
        rrca
        and 6
        add a, obj & 255
        ld l, a
        ld h, obj >> 8
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a
        add hl, de
        ld e, c
        ld d, 0
        or a
        sbc hl, de
        ld a, h                         ; far beyond a side?
        inc a
        cp 2
        jr nc, tr_2
        push hl
        ld hl, (nxt)
        ld de, bdst                     ; the rest, as PIECE wants it
        ld bc, 9
        ldir
        pop hl
        call piece
tr_2:   ld hl, (nxt)
        ld de, 9
        add hl, de
        jr trains

; the trains and the camera
move:   ld a, (pause)
        or a
        ret nz
        ld hl, (turn)
        inc hl
        ld (turn), hl
        ld hl, (obj + 2)                ; far away: a dot each time, to the left, once; the near one
        ld de, FARN                     ; starts it again when it leaves (never both: less to copy)
        add hl, de
        bit 7, h
        jr nz, mv_1
        ld hl, (obj + 2)
        dec hl
        ld (obj + 2), hl
mv_1:   ld hl, (obj + 4)                ; the near one, to the right; beyond the sides it takes its time
        ld de, NEARV
        add hl, de
        ld (obj + 4), hl
        ld de, NEAR1
        or a
        sbc hl, de
        bit 7, h
        jr nz, mv_2
        ld hl, NEAR0
        ld (obj + 4), hl
        ld hl, FAR0
        ld (obj + 2), hl
mv_2:   ld a, (auto)
        or a
        jr z, mv_4
        ld hl, (turn)                   ; by itself: slower and slower to each end and back
        ld a, h
        and 1
        add a, sine >> 8
        ld h, a
        ld b, (hl)
        ld hl, cam
        ld a, (hl)
        cp b
        ret z
        jr c, mv_3
        sub b                           ; two dots at most, if the keys have left it far
        cp 3
        ld a, b
        jr c, mv_x
        ld a, (hl)
        sub 2
        jr mv_x
mv_3:   ld a, b
        sub (hl)
        cp 3
        ld a, b
        jr c, mv_x
        ld a, (hl)
        add a, 2
mv_x:   ld (hl), a
        ret
mv_4:   ld a, (want)                    ; the keys: the speed changes a quarter of a dot each time
        ld hl, vel
        sub (hl)
        jr z, mv_6
        jp m, mv_5
        inc (hl)
        jr mv_6
mv_5:   dec (hl)
mv_6:   ld e, (hl)
        ld a, e
        rlca
        sbc a, a
        ld d, a
        ld a, (cam)
        ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        ld a, (camf)
        or l
        ld l, a
        add hl, de
        ld a, l
        and 3
        ld (camf), a
        srl h
        rr l
        srl h
        rr l
        ld a, l
        cp CAM0
        jr c, mv_7
        cp CAM1 + 1
        jr nc, mv_8
        ld (cam), a
        ret
mv_7:   ld a, CAM0
        jr mv_9
mv_8:   ld a, CAM1
mv_9:   ld (cam), a
        xor a
        ld (vel), a
        ld (camf), a
        ret

; left and right move the camera; space: by itself again; ESC stops all
keys:   ld a, 7
        call row
        ld b, a
        ld a, 8
        call row
        ld c, a
        ld d, 0
        bit 4, c
        jr nz, ky_1
        ld d, 0 - 8
ky_1:   bit 7, c
        jr nz, ky_2
        ld d, 8
ky_2:   ld a, d
        ld (want), a
        or a
        jr z, ky_4
        xor a
        ld (auto), a
ky_4:   bit 0, c
        jr nz, ky_3
        ld a, 1
        ld (auto), a
        xor a
        ld (vel), a
ky_3:   ld a, b
        and 4
        ld hl, keyold
        cp (hl)
        ld (hl), a
        ret z
        or a
        ret nz
        ld a, (pause)
        xor 1
        ld (pause), a
        ret
row:    ld d, a
        in a, (0xAA)
        and 0xF0
        or d
        out (0xAA), a
        in a, (0xA9)
        ret

; ---------------------------------------------------------------- the panel
; pictures a second, when it is another
figures:
        ld a, (fps)
        ld hl, drawn
        cp (hl)
        ret z
        ld (hl), a
        ld d, 40
; A = 0 to 99 -> two figures in the panel's source, from the dot D on
two:    ld hl, hid                      ; (SEND: not in the second place)
        ld e, (hl)
        ld (hl), 0
        ld b, 0 - 1
tw_1:   inc b
        sub 10
        jr nc, tw_1
        add a, 10
        push af
        ld a, b
        call digit
        ld a, d
        add a, 8
        ld d, a
        pop af
        call digit
        ld a, e
        ld (hid), a
        ret
digit:  push de
        add a, a
        add a, a
        add a, a
        ld e, a
        ld hl, dgt
        push de
        ld de, one
        ld bc, 17
        ldir
        pop de
        ld a, e
        ld (one + 1), a
        ld a, d
        ld (one + 5), a
        ld hl, one
        call send
        pop de
        ret
dgt:    db 0, 0, 0
        dw V_DIGIT
        db 0, 0
        dw V_PANEL
        db 8, 0, PANELH, 0, 0, 0, 0xD0, 0xFF
; how many times the Z80 of 3.58 MHz, with a decimal
panel:
        ld hl, (speed)
        ld de, 75                       ; to the nearest
        add hl, de
        ld de, 149
        ld b, 0 - 1
        or a
pn_1:   inc b
        sbc hl, de
        jr nc, pn_1
        ld a, b
        cp 100
        jr c, pn_2
        ld a, 99
pn_2:   ld b, 0 - 1
pn_3:   inc b
        sub 10
        jr nc, pn_3
        add a, 10
        push af
        ld a, b
        ld d, PANELX
        call digit
        pop af
        ld d, PANELX + 16
        call digit
pn_5:   in a, (VDP_CTRL)
        rrca
        jr c, pn_5
        ret

; ---------------------------------------------------------------- commands
; PW x PH dots from PSX, PSY of a bank -> a command for the hidden place, at HL (signed), PY; cut at the sides
piece:  ld a, h
        or a
        jr z, pc_2
        inc a
        ret nz                          ; all of it beyond the right side
        ex de, hl                       ; DE = -the part that is cut
        ld hl, (pw)
        add hl, de
        ret nc                          ; beyond the left one
        ld a, h
        or l
        ret z
        ld (pw), hl
        ld a, (psx)
        sub e
        ld (psx), a
        ld e, 0
        jr pc_3
pc_2:   ld e, l                         ; E = DX
        ld a, l
        or a
        jr z, pc_3
        ld d, 0
        ld hl, 256
        sbc hl, de                      ; (OR A: no carry)
        ld bc, (pw)
        push hl
        sbc hl, bc
        pop hl
        jr nc, pc_3
        ld (pw), hl
pc_3:   ld c, e
        ld hl, (gw)
        ld a, (bdst)                    ; to bank 1, from which one
        ld (hl), a
        inc hl
        ld a, (psx)
        ld (hl), a
        inc hl
        ld (hl), 0
        inc hl
        ld de, (psy)
        ld (hl), e
        inc hl
        ld (hl), d
        inc hl
        ld (hl), c
        inc hl
        ld (hl), 0
        inc hl
        ld de, (py)                     ; PY and PH
        ld (hl), e
        inc hl
        inc hl                          ; (SEND knows which place)
        ld bc, (pw)
        ld (hl), c
        inc hl
        ld (hl), b
        inc hl
        ld (hl), d
        inc hl
        xor a
        ld (hl), a
        inc hl
        ld (hl), a
        inc hl
        ld (hl), a
        inc hl
        ld a, (bop)
        ld (hl), a
        inc hl
        ld (gw), hl
        ret

; ---------------------------------------------------------------- interrupts
; the split must come at the same instant after the interrupt, however fast the Z80 is
isrt:   push af
        ld a, (spl)
sp_d:   dec a
        jr nz, sp_d
        pop af
isr:    push af
        push hl
        ld a, 1
        out (VDP_CTRL), a
        ld a, 0x80 + 15
        out (VDP_CTRL), a
        in a, (VDP_CTRL)                ; S#1: bit 0, the line of R#19 is over
        rrca
        jr nc, is_v
        ; the next line ends some 230 cycles after the interrupt: R#26 and R#27 change
        ; there, as close to each other as can be. No change here without a test
        ld hl, (sptr)
        push bc
        push de
        ld a, (hl)
        out (VDP_CTRL), a
        inc hl
        ld b, (hl)
        ld c, VDP_CTRL
        ld d, 0x80 + 27
        ld a, 0x80 + 26
        out (VDP_CTRL), a
        out (c), b
        out (c), d
        pop de
        pop bc
        inc hl
        ld a, (hl)
        out (VDP_CTRL), a
        ld a, 0x80 + 19
        out (VDP_CTRL), a
        inc hl
        ld (sptr), hl
is_e:   ld a, 2
        out (VDP_CTRL), a
        ld a, 0x80 + 15
        out (VDP_CTRL), a
        pop hl
        pop af
        ei
        ret
is_v:   xor a
        out (VDP_CTRL), a
        ld a, 0x80 + 15
        out (VDP_CTRL), a
        in a, (VDP_CTRL)                ; S#0: the blank
        rlca
        jr nc, is_e
        ld hl, bcount
        inc (hl)
        ld a, (ready)
        or a
        jr z, is_l
        xor a
        ld (ready), a
        ld a, (hid)
        ld (shown), a
        ld a, (cam)
        ld (camsh), a
        ld hl, (frame)
        inc hl
        ld (frame), hl
        ld hl, count
        inc (hl)
        jr is_s
is_l:   ld hl, (late)
        inc hl
        ld (late), hl
is_s:   ld a, (shown)                   ; R#26 = 0 or 32: the place
        rrca
        rrca
        rrca
        out (VDP_CTRL), a
        ld a, 0x80 + 26
        out (VDP_CTRL), a
        xor a
        out (VDP_CTRL), a
        ld a, 0x80 + 27
        out (VDP_CTRL), a
        ld a, HZ - 2
        out (VDP_CTRL), a
        ld a, 0x80 + 19
        out (VDP_CTRL), a
        ld a, (shown)
        rrca
        ld l, a
        ld h, sched >> 8
        ld (sptr), hl
        ld hl, secs
        inc (hl)
        ld a, (hl)
        cp 60
        jp c, is_e
        ld (hl), 0
        inc hl
        ld a, (hl)
        ld (hl), 0
        inc hl
        ld (hl), a
        jp is_e

; turns of a loop from one blank to the next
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
        ld (speed), hl
        ld hl, bcount                   ; the same, and two reads of the VDP each turn:
        ld a, (hl)                      ; a Z80 does 1.6 times fewer turns, a turbo R at 98h 3 or more
vl_d:   cp (hl)
        jr z, vl_d
        ld b, (hl)
        ld hl, 0
vl_e:   inc hl
        in a, (VDP_CTRL)
        in a, (VDP_CTRL)
        ld a, (bcount)
        cp b
        jr z, vl_e
        ld d, h
        ld e, l
        add hl, hl                      ; 2.25 times
        srl d
        rr e
        srl d
        rr e
        add hl, de
        ld de, (speed)
        or a
        sbc hl, de
        jr nc, vl_f
        ld a, 2
        ld (slow), a
vl_f:   ld hl, (speed)
        ld de, SPEED1
        or a
        sbc hl, de
        ret c
        ld a, h
        or a
        ret z                           ; hardly more: as it is
        add hl, hl
        ld a, h
        inc a
        ld (spl), a
        ld hl, isrt
        di
        ld (0xC9CA), hl
        ei
        ret

; ---------------------------------------------------------------- the VDP
wreg:   out (VDP_CTRL), a
        ld a, b
        or 0x80
        out (VDP_CTRL), a
        ret
wregi:  set 7, b                        ; the same with the interrupts on
        di
        out (VDP_CTRL), a
        ld a, b
        out (VDP_CTRL), a
        ei
        ret
upload: ld hl, pages                    ; ROM banks from 14 on -> the VRAM's pages in this list
        ld c, 14
up_1:   ld a, (hl)
        cp 0xFF
        ret z
        inc hl
        push hl
        push bc
        ld d, a
        ld a, c
        ld (0x7000), a
        ld a, d
        rrca
        rrca
        rrca
        rrca
        and 15
        ld b, 28
        call wreg
        ld a, d
        and 15
        ld b, 14
        call wreg
        xor a
        out (VDP_CTRL), a
        ld a, 0x40
        out (VDP_CTRL), a
        ld hl, 0x8000
        ld bc, VDP_DATA
        ld d, 64
up_2:   otir
        dec d
        jr nz, up_2
        pop bc
        pop hl
        inc c
        jr up_1
vdp_init:
        ld a, 1
        ld b, 15
        call wreg
        in a, (VDP_CTRL)
        rrca
        and 0x1F
        push af
        xor a
        ld b, 15
        call wreg
        pop af
        cp 2
        ld hl, msg_vdp
        jp c, stop
        xor a
        out (VDP_PORT4), a              ; unlock R#20, R#21
        ld b, 21
        call wreg
        ld a, 0x1F                      ; EPAL, SP3, ILNS, SVNS, HS
        ld b, 20
        call wreg
        ld hl, regs
vi_1:   ld a, (hl)
        cp 0xFF
        jr z, vi_2
        ld b, a
        inc hl
        ld a, (hl)
        inc hl
        call wreg
        jr vi_1
vi_2:   ld b, 16                        ; palette
        xor a
        call wreg
        ld hl, T_PAL
        ld bc, VDP_PAL
        otir
        otir
        otir
        ld a, 47                        ; commands: the whole bank
        ld b, 17
        call wreg
        ld hl, vi_w
        ld bc, 12 * 256 + VDP_IND
        otir
        ret
vi_w:   dw 256, 0, 0, 0, 255, 1023
regs:   db 1, 0x00, 0, 0x0E, 2, 0x3F, 5, 0x03, 6, 0x7F, 6, 0x00, 7, 0x00, 8, 0x0A, 9, 0x80, 11, 0x04, 15, 0, 18, 0, 19, 0xFF, 23, 0, 25, 3, 26, 0, 27, 0, 28, 0, 29, 0x21, 30, 0, 45, 0, 0xFF
stop:   ld sp, 0xF000
        push hl
        xor a
        ld b, 20
        call wreg
        call 0x006C
        pop hl
st_1:   ld a, (hl)
        or a
        jr z, st_2
        push hl
        call 0x00A2
        pop hl
        inc hl
        jr st_1
st_2:   di
        jr st_2
msg_vdp:
        db "PATIO: V9968 not found.", 0
pages:  include "out/paginas.asm"
lista1: include "out/lista1.asm"
lista2: include "out/lista2.asm"
b0_end:
        ds 0x8000 - $, 0
