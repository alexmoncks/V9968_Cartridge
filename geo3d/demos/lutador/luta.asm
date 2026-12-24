; SPDX-License-Identifier: MIT
; Copyright (c) 2026 Alex Moncks
; ============================================================================
; luta.asm - two fighters on an animated stage with parallax, 60 pictures a
; second, SCREEN 8 + Sprite Mode 3 on a V9968 with 4 MB (ASCII16 MegaROM made
; by luta.py; no geo3d needed)
;
; Fighters, fireballs, sparks, shadows and bars are sprites (15 colours each).
; A fighter's pose is copied, when it changes, to his hidden slot of the
; sprite sheet. The trains and the floor are one still picture 512 dots wide:
; a line interrupt every STRIP lines gives each strip its own scroll. Only the
; city and the roofs over it (lines 0 to YH) are drawn, on the hidden one of
; two places, chosen by the scroll too.
;
; VRAM (flat, SP3 = 1): bank 0 layers of the city; bank 1 pages 0-1 the two
; city places (lines 0-YH) and the still stage, pages 2-3 the Super's
; background; bank 2 the sprite sheet (page 0: slots) and, at 20000h, two
; attribute tables; bank 3 on the poses, 4 bits a dot.
; Interrupts: IM 2. R#15 = 2 outside the interrupt, so CE is one IN away; a
; pair of OUTs to the control port needs DI. Commands wait in a queue.
; Names that start with A_, as in CP A_X, are read as register A by z80asm.
; ============================================================================
        include "out/inc/luta_equ.asm"
VDP_DATA:   equ PORT_BASE
VDP_CTRL:   equ PORT_BASE + 1
VDP_PAL:    equ PORT_BASE + 2
VDP_IND:    equ PORT_BASE + 3
VDP_PORT4:  equ PORT_BASE + 4
LIFEMAX:    equ 104
SPLITNOP:   equ 11
GAUGEMAX:   equ 64
BODY:       equ 34              ; the fighters' bodies stay this far apart
F_VOLTA:    equ 0
F_SEGURA:   equ 1
F_LIVRE:    equ 2
F_AR:       equ 3
; RAM
my_slot:    equ 0xC000
frame:      equ 0xC001          ; 2: pictures shown
late:       equ 0xC003          ; 2: blanks without a new picture
ready:      equ 0xC005          ; 1: the hidden picture is complete
paused:     equ 0xC006
hold:       equ 0xC008          ; 0 left 1 right 2 up 3 down 4 space 5 N 6 K 7 G
hit:        equ 0xC009
hold2:      equ 0xC00A          ; 0 Z 1 X 2 A 3 S 4 C 5 V 6 B 7 D
hit2:       equ 0xC00B
cam:        equ 0xC00C
farn:       equ 0xC00D
fart:       equ 0xC00E
aion:       equ 0xC00F
shown:      equ 0xC010          ; 0 / 1: city place, attribute and scroll tables on show
hid:        equ 0xC011          ; the others
sptr:       equ 0xC012          ; 2: next entry of the scroll table on show
pend:       equ 0xC014          ; keys pressed during a hit stop
aipos:      equ 0xC018
aitime:     equ 0xC019
foe:        equ 0xC01A          ; 2
shot:       equ 0xC01C          ; 2
stopt:      equ 0xC01E          ; hit stop
superf:     equ 0xC01F          ; blanks left of a Super's opening
superw:     equ 0xC020          ; 2: whose
kot:        equ 0xC022          ; blanks since the K.O., down to 0
sparkn:     equ 0xC023
satp:       equ 0xC024          ; 2
qr:         equ 0xC028          ; 2
qw:         equ 0xC02A          ; 2
qn:         equ 0xC02C
bop:        equ 0xC02D
boff:       equ 0xC02E
chn:        equ 0xC02F          ; next sound channel
psg:        equ 0xC030          ; 3 x 2: next step of each channel, 0 = silent
wx:         equ 0xC038          ; 2: sprites being placed: column,
wy:         equ 0xC03A          ; 2: line,
wn:         equ 0xC03C          ; columns of 16,
wmx:        equ 0xC03D          ; dots shown a column,
wmy:        equ 0xC03E          ; lines shown,
wat:        equ 0xC03F          ; TP, RVX, palette set,
wsz:        equ 0xC040          ; SZ << 6,
wpg:        equ 0xC041          ; sheet page << 4,
wpat:       equ 0xC042          ; PY, PX
wst:        equ 0xC044          ; 2: step from one to the next
hdmg:       equ 0xC046          ; a hit: damage, answer, stop, sound
hanim:      equ 0xC047
hstop:      equ 0xC048
hsnd:       equ 0xC049
; objects, IX
O_X:        equ 0               ; 2
O_MIR:      equ 2               ; 1: faces right
O_ANIM:     equ 3
O_STEP:     equ 4
O_TIME:     equ 5
O_POSES:    equ 6               ; 2
O_ANIMS:    equ 8               ; 2
O_ON:       equ 10
O_DY:       equ 11
O_KIND:     equ 12              ; 0 fighter, 1 fireball or effect
O_LIFE:     equ 13
O_GAUGE:    equ 14
O_COMBO:    equ 15              ; hits taken in a row
O_CTIME:    equ 16              ; blanks left of his "n HITS"
O_HITOK:    equ 17              ; his blow landed: he may cancel it
O_FLASH:    equ 18
O_SLOT:     equ 19
O_SPOSE:    equ 20              ; the pose in his slot
O_PAL:      equ 21
O_SHOWN:    equ 22
O_BHITS:    equ 23              ; fireball: hits left
O_BWAIT:    equ 24
O_ME:       equ 25
OSIZE:      equ 32
f1:         equ 0xC080
f2:         equ 0xC0A0
s1:         equ 0xC0C0
s2:         equ 0xC0E0
e1:         equ 0xC100          ; sparks
e2:         equ 0xC120
e3:         equ 0xC140          ; aura
sched:      equ 0xC200          ; 2 x 128: R#2, R#26, first line, then R#26, R#27, next line
satbuf:     equ 0xC300          ; 512
queue:      equ 0xC500          ; 16 bytes a command: R#30, R#32-R#46
im2tab:     equ 0xC800
tab26:      equ 0xCB00          ; and 27 at CC00: R#26, R#27 for an offset
hudd:       equ 0xC04C          ; tables that still lack the bars' last change
camn:       equ 0xC04D          ; the camera of the next picture
places:     equ 0xC058          ; 2 x 2: camera and smoke drawn in each city place
tpl:        equ 0xC050          ; 8: a sprite's attributes
NHUD:       equ 15              ; (z80asm reads a name defined later as 0 here)
HUDB:       equ NHUD * 8

        org 0x4000
        db "AB"
        dw init, 0, 0, 0
        ds 6, 0
        db "ROM_AS16"
        include "../../tools/mapper_tag_ascii16.asm"
init:   di
        ld sp, 0xF000
        ld hl, 0xC000
        ld de, 0xC001
        ld bc, 0x7FF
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
        call reset
        ld a, 1
        ld (aion), a
        ld a, FARRATE
        ld (fart), a
        ld hl, im2tab                   ; IM 2: any vector -> C9C9h
        ld de, im2tab + 1
        ld bc, 256
        ld (hl), 0xC9
        ldir
        ld hl, tab26
sc_t:   ld a, l
        srl a
        srl a
        srl a
        ld c, a
        ld a, l
        and 7
        jr z, sc_u
        inc c
sc_u:   ld (hl), c
        neg
        and 7
        inc h
        ld (hl), a
        dec h
        inc l
        jr nz, sc_t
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
        ld a, 0xFF
        ld (sched + 2), a
        ld a, 0x7F
        ld (sched), a
        ld a, 3                         ; MSK, two pages wide
        ld b, 25
        call wreg
        ld a, 0xFF
        ld b, 19
        call wreg
        in a, (VDP_CTRL)
        ld a, 0x08                      ; sprites on
        ld b, 8
        call wreg
        ld a, 0x1E                      ; line interrupts
        ld b, 0
        call wreg
        ld a, 0x60                      ; display, blank interrupts
        ld b, 1
        call wreg
        ld a, 2
        ld b, 15
        call wreg
        ei

main:   ld a, (ready)                   ; the last picture is on show?
        or a
        jr nz, main
        ld a, (shown)
        xor 1
        ld (hid), a
        ld hl, queue
        ld (qr), hl
        ld (qw), hl
        xor a
        ld (qn), a
        ; the city first: the VDP draws while the Z80 thinks
        ld a, (camn)
        ld (cam), a
        ld hl, places
        ld a, (hid)
        or a
        jr z, mn_0
        inc hl
        inc hl
mn_0:   ld a, (cam)
        ld d, a
        ld a, (farn)
        ld e, a
        ld a, (hl)
        cp d
        jr nz, mn_c
        inc hl
        ld a, (hl)
        dec hl
        cp e
        jr z, mn_k                      ; already there
mn_c:   ld (hl), d
        inc hl
        ld (hl), e
        call city
mn_k:   call keys
        call sound
        call pump
        ld a, (hit)
        bit 4, a
        jr z, mn_1
        ld a, (paused)
        xor 1
        ld (paused), a
mn_1:   ld a, (hit)
        bit 5, a
        jr z, mn_2
        ld a, 1
        ld (paused), a
        call logic
        jr mn_4
mn_2:   ld a, (paused)
        or a
        call z, logic
mn_4:   call pump
        call sprites
        call scrolls
mn_5:   call pump
        ld a, (qn)
        or a
        jr nz, mn_5
mn_6:   in a, (VDP_CTRL)
        rrca
        jr c, mn_6
        call attributes
        ld a, 1
        ld (ready), a
        jp main

wreg:   out (VDP_CTRL), a
        ld a, b
        or 0x80
        out (VDP_CTRL), a
        ret

; ---------------------------------------------------------------- interrupts
isr:    push af
        push hl
        ld a, 1
        out (VDP_CTRL), a
        ld a, 0x80 + 15
        out (VDP_CTRL), a
        in a, (VDP_CTRL)                ; S#1: bit 0, the line of R#19 is over
        rrca
        jr nc, is_v
        ; the next line ends some 230 cycles after the interrupt: write then
        ; (testar_luta.py shows a wrong line where this is early or late)
        ld hl, (sptr)
        ds SPLITNOP, 0                  ; NOPs
        ld a, (hl)
        out (VDP_CTRL), a
        ld a, 0x80 + 26
        out (VDP_CTRL), a
        inc hl
        ld a, (hl)
        out (VDP_CTRL), a
        ld a, 0x80 + 27
        out (VDP_CTRL), a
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
        ld a, (ready)
        or a
        jr z, is_l
        xor a
        ld (ready), a
        ld a, (hid)
        ld (shown), a
        ld hl, (frame)
        inc hl
        ld (frame), hl
        jr is_s
is_l:   ld hl, (late)
        inc hl
        ld (late), hl
is_s:   ld a, (shown)
        rlca
        rlca
        or 3
        out (VDP_CTRL), a
        ld a, 0x80 + 5                  ; attributes at 20000h or 20200h
        out (VDP_CTRL), a
        ld a, (shown)
        rrca
        ld l, a                         ; its scroll table
        ld h, sched >> 8
        ld a, (hl)
        out (VDP_CTRL), a
        ld a, 0x80 + 2
        out (VDP_CTRL), a
        inc hl
        ld a, (hl)
        out (VDP_CTRL), a
        ld a, 0x80 + 26
        out (VDP_CTRL), a
        inc hl
        xor a
        out (VDP_CTRL), a
        ld a, 0x80 + 27
        out (VDP_CTRL), a
        ld a, (hl)
        out (VDP_CTRL), a
        ld a, 0x80 + 19
        out (VDP_CTRL), a
        inc hl
        ld (sptr), hl
        jr is_e

; ---------------------------------------------------------------- the queue
; pump: the next command, if the last one is over
pump:   ld a, (qn)
        or a
        ret z
        in a, (VDP_CTRL)
        rrca
        ret c
        ld hl, qn
        dec (hl)
        ld hl, (qr)
        di
        ld a, (hl)
        out (VDP_CTRL), a
        ld a, 0x80 + 30
        out (VDP_CTRL), a
        ld a, 32
        out (VDP_CTRL), a
        ld a, 0x80 + 17
        out (VDP_CTRL), a
        ei
        inc hl
        ld bc, 15 * 256 + VDP_IND
        otir
        ld (qr), hl
        ret
; HL = the free entry; it counts from now on (pump cannot run before the
; caller has filled it)
qnew:   ld hl, qn
        inc (hl)
        ld hl, (qw)
        ld a, l
        add a, 16
        ld (qw), a
        ret nc
        ld a, h
        inc a
        ld (qw + 1), a
        ret

; ---------------------------------------------------------------- the city
city:   ld a, (cam)                     ; HL -> the offsets for this place
        call off_ptr
        ld a, 0xD0
        ld (bop), a
        ld a, (hl)
        ld (boff), a
        push hl
        ld a, (farn)
        ld hl, 0
        or a
        jr z, ct_1
        ld b, a
        ld de, 2 * YA
ct_0:   add hl, de
        djnz ct_0
ct_1:   ex de, hl
        ld bc, YA
        call band
        call pump
        ld de, S_FARS
        ld bc, YA * 256 + YH - YA
        call band
        pop hl
        inc hl
        ld a, (hl)
        ld (boff), a
        ld a, 0x98                      ; TIMP: the roofs over the city
        ld (bop), a
        ld de, S_MIDT
        ld bc, MTOP * 256 + YH - MTOP
        call band
        jp pump
off_ptr:
        ld l, a
        ld h, 0
        ld e, a
        ld d, h
        ld b, NBAND - 1
op_1:   add hl, de
        djnz op_1
        ld de, T_OFF
        add hl, de
        ret
; DE = line in bank 0, B = line on the screen, C = height
band:   push bc
        push de
        ld a, (boff)
        call bd_1
        pop de
        pop bc
        ld l, c                         ; the second half, below the first
        ld h, 0
        add hl, de
        ex de, hl
        ld a, (boff)
        or a
        ret z
        push bc
        call qnew
        pop bc
        ld (hl), 0x10
        inc hl
        ld (hl), 0                      ; SX = 0
        call bd_2
        ld a, (boff)
        neg
        ld (hl), a                      ; DX = 256 - offset
        call bd_3
        ld a, (boff)
        ld (hl), a                      ; NX = offset
        inc hl
        ld (hl), 0
        jr bd_4
bd_1:   push bc
        call qnew
        pop bc
        ld (hl), 0x10
        inc hl
        ld a, (boff)
        ld (hl), a                      ; SX = offset
        call bd_2
        ld (hl), 0                      ; DX = 0
        call bd_3
        ld a, (boff)
        neg
        ld (hl), a                      ; NX = 256 - offset
        inc hl
        ld (hl), 0
        jr nz, bd_4
        ld (hl), 1
bd_4:   inc hl
        ld (hl), c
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
        ret
bd_2:   inc hl
        ld (hl), 0
        inc hl
        ld (hl), e
        inc hl
        ld (hl), d
        inc hl
        ret
bd_3:   inc hl
        ld (hl), 0
        inc hl
        ld (hl), b                      ; DY
        inc hl
        ld a, (hid)
        ld (hl), a
        inc hl
        ret

; ---------------------------------------------------------------- the scroll
scrolls:
        ld a, (hid)
        rrca
        ld e, a
        ld d, sched >> 8
        ld a, (superf)
        or a
        jr z, sc_n
        ld a, 0x7F                      ; the Super's background, two pictures
        ld (de), a
        inc de
        ld a, (superf)
        and 4
        rlca
        rlca
        rlca
        ld (de), a
        inc de
        ld a, 0xFF
        ld (de), a
        ret
sc_n:   ld a, 0x3F
        ld (de), a
        inc de
        ld a, (hid)
        rrca
        rrca
        rrca
        ld (de), a                      ; R#26 = 0 or 32: the city's place
        inc de
        ld a, YH - 2
        ld (de), a
        inc de
        push de
        ld a, (cam)
        call off_ptr
        pop de
        inc hl
        ld c, YC - 2
        ld b, NSTRIP + 1
sc_1:   ld a, (hl)                      ; offset o: R#26 = (o + 7) / 8, R#27 = -o & 7
        inc hl
        push hl
        ld l, a
        ld h, tab26 >> 8
        ld a, (hl)
        ld (de), a
        inc de
        inc h
        ld a, (hl)
        ld (de), a
        inc de
        ld a, c
        ld (de), a
        inc de
        add a, STRIP
        ld c, a
        pop hl
        djnz sc_1
        dec de
        ld a, 0xFF
        ld (de), a
        ret

; ---------------------------------------------------------------- sprites
sprites:
        call bars
        ld hl, satbuf + HUDB
        ld (satp), hl
        ld ix, e1
        call object
        ld ix, e2
        call object
        ld ix, e3
        call object
        call words
        ld ix, s1
        call object
        ld ix, s2
        call object
        call pump
        ld ix, f1
        call fighter
        call pump
        ld ix, f2
        call fighter
        call pump
        ld ix, f1
        call shadow
        ld ix, f2
        call shadow
        ld hl, (satp)                   ; Y = 216: no more
        ld (hl), 216
        inc hl
        ld (hl), 0
        inc hl
        ld (satp), hl
        ret

; the row of sprites described by wx ... wpat
place:  ld a, (wn)
        or a
        ret z
        ld a, (wy)
        ld (tpl), a
        ld a, (wy + 1)
        and 3
        ld hl, wsz
        or (hl)
        ld (tpl + 1), a
        ld a, (wmy)
        ld (tpl + 2), a
        ld a, (wat)
        ld (tpl + 3), a
        ld a, (wmx)
        ld (tpl + 6), a
        ld e, a
        ld d, 0
        ld a, (wn)
        ld b, a
        ld hl, (wx)
        ld a, (wat)
        bit 4, a
        jr z, pc_1
        dec b                           ; mirrored: from the right
        jr z, pc_0
pc_a:   add hl, de
        djnz pc_a
pc_0:   push hl
        ld hl, 0
        or a
        sbc hl, de
        ex de, hl
        pop hl
        ld a, (wn)
        ld b, a
pc_1:   ld (wst), de
        ld de, (satp)
        ; HL = column, DE -> the table, B = sprites
        ld a, h                         ; all of it on the screen: no tests
        or a
        jr nz, pc_2
        ld a, (wat)
        bit 4, a
        jr nz, pc_f                     ; (mirrored: H = 0 for the rightmost)
        ld a, (wn)
        dec a
        jr z, pc_f
        ld a, l
        cp 0 - 96
        jr nc, pc_2
pc_f:   ld a, (wat)
        bit 4, a
        jr z, pc_g
        ld a, l
        cp 96
        jr c, pc_2
pc_g:   ld a, (wmx)
        cp 16
        jr nz, pc_2
        ld a, (wpg)
        ld (tpl + 5), a
        ld a, (wpat)
        ld (tpl + 7), a
        ld a, l
        ld (tpl + 4), a
        ld c, 0xFF                      ; (LDI must not borrow from B)
pc_h:   ld hl, tpl
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        dec hl
        inc (hl)
        ld hl, wst
        ld a, (tpl + 4)
        add a, (hl)
        ld (tpl + 4), a
        djnz pc_h
        ld l, a
        ld h, 0
        ld (wx), hl
        ld a, (tpl + 7)
        ld (wpat), a
        ld (satp), de
        ret
pc_2:   ld a, h
        or a
        jr z, pc_3
        inc a
        jr nz, pc_4
        ld a, (wmx)                     ; partly out at the left?
        add a, l
        jr nc, pc_4
pc_3:   ld a, l
        ld (tpl + 4), a
        ld a, h
        and 3
        ld c, a
        ld a, (wpg)
        or c
        ld (tpl + 5), a
        ld a, (wpat)
        ld (tpl + 7), a
        push hl
        ld hl, tpl
        ld a, b
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ld b, a
        pop hl
pc_4:   ld a, (wpat)
        inc a
        ld (wpat), a
        push de
        ld de, (wst)
        add hl, de
        pop de
        djnz pc_2
        ld (wx), hl
        ld (satp), de
        ret

; HL = the object's column on the screen
scr_x:  ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        ld a, (cam)
        ld e, a
        ld d, 0
        or a
        sbc hl, de
        ret
; HL + (A, signed)
addsx:  ld e, a
        rlca
        sbc a, a
        ld d, a
        add hl, de
        ret
; the step's place: C = dx (to the right), B = dy; A = pose; IY = its entry
posture:
        call step_ptr
        ld a, (hl)
        inc hl
        ld c, (hl)
        inc hl
        ld b, (hl)
        push af
        ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
        ld e, (ix + O_POSES)
        ld d, (ix + O_POSES + 1)
        add hl, de
        push hl
        pop iy
        bit 0, (ix + O_MIR)
        jr nz, po_1
        ld a, c
        neg
        ld c, a
po_1:   pop af
        ret
; wx from the step, the anchor and the direction
column: push bc
        call scr_x
        pop bc
        ld a, c
        call addsx
        ld e, (iy + 6)
        bit 0, (ix + O_MIR)
        jr z, cl_1
        ld a, (iy + 4)
        dec a
        sub e
        ld e, a
cl_1:   ld d, 0
        or a
        sbc hl, de
        ld (wx), hl
        ret
; A = top line's distance from the floor, upwards; plus B and O_DY
line_y: ld e, a
        ld d, 0
        ld hl, FEET - 1                 ; a sprite starts at Y + 1
        or a
        sbc hl, de
        ld a, b
        call addsx
        ld a, (ix + O_DY)
        call addsx
        ld (wy), hl
        ret
mirbit: xor a
        bit 0, (ix + O_MIR)
        ret z
        ld a, 0x10
        ret

fighter:
        call posture
        cp (ix + O_SPOSE)
        jr z, fg_1
        ld (ix + O_SPOSE), a            ; a new pose: into the hidden slot
        ld a, (ix + O_SLOT)
        xor 1
        ld (ix + O_SLOT), a
        push bc
        call to_slot
        pop bc
fg_1:   call column
        ld a, (iy + 7)
        call line_y
        ld a, (iy + 4)
        rrca
        rrca
        rrca
        rrca
        ld (wn), a
        ld a, 16
        ld (wmx), a
        ld a, 128
        ld (wmy), a
        call mirbit
        ld c, a
        ld a, (ix + O_FLASH)            ; hit: white for a moment
        or a
        ld a, PS_BRANCO
        jr nz, fg_2
        ld a, (ix + O_PAL)
fg_2:   or c
        ld (wat), a
        ld a, 0xC0
        ld (wsz), a
        xor a
        ld (wpg), a
        ld a, (ix + O_SLOT)
        or a
        jr z, fg_3
        ld a, 7
fg_3:   ld c, a
        ld a, (ix + O_ME)
        rrca                            ; the second fighter's: from line 128
        or c
        ld (wpat), a
        jp place

; copies of the pose IY to the slot: HMMM 4 bits a dot, then the lines below
to_slot:
        call qnew
        ld a, (iy + 0)
        or 0x20
        ld (hl), a                      ; from the pose's bank to bank 2
        inc hl
        ld a, (iy + 1)
        ld (hl), a
        inc hl
        ld (hl), 0
        inc hl
        ld a, (iy + 2)
        ld (hl), a
        inc hl
        ld a, (iy + 3)
        ld (hl), a
        inc hl
        call ts_x
        ld a, (ix + O_ME)
        rrca
        ld (hl), a                      ; DY
        inc hl
        ld (hl), 0
        inc hl
        call ts_w
        ld a, (iy + 5)
        ld (hl), a
        inc hl
        ld (hl), 0
        inc hl
        ld (hl), 0
        inc hl
        ld (hl), 0x80                   ; FG4
        inc hl
        ld (hl), 0xD0
        ld a, 128
        sub (iy + 5)
        ret z
        ld c, a
        push bc
        call qnew
        pop bc
        ld (hl), 0x20
        ld de, 5
        add hl, de
        call ts_x
        ld a, (ix + O_ME)
        rrca
        add a, (iy + 5)
        ld (hl), a
        inc hl
        ld (hl), 0
        inc hl
        call ts_w
        ld (hl), c
        inc hl
        ld (hl), 0
        inc hl
        ld (hl), 0
        inc hl
        ld (hl), 0x80
        inc hl
        ld (hl), 0xC0                   ; HMMV
        ret
ts_x:   ld a, (ix + O_SLOT)
        or a
        jr z, ts_1
        ld a, 112
ts_1:   ld (hl), a
        inc hl
        ld (hl), 0
        inc hl
        ret
ts_w:   ld a, (iy + 4)
        ld (hl), a
        inc hl
        ld (hl), 0
        inc hl
        ret

; a fireball, a spark, the aura
object: ld a, (ix + O_ON)
        or a
        ret z
        call posture
        call column
        ld a, (iy + 7)
        call line_y
        ld a, (iy + 4)
        rrca
        rrca
        rrca
        rrca
        ld (wn), a
        ld a, 16
        ld (wmx), a
        ld a, (iy + 5)
        ld (wmy), a
        call mirbit
        or (ix + O_PAL)
        ld (wat), a
        ld a, (iy + 0)
        rrca
        rrca
        ld (wsz), a
        ld a, (iy + 3)
        rlca
        rlca
        rlca
        rlca
        ld (wpg), a
        ld a, (iy + 1)
        rrca
        rrca
        rrca
        rrca
        or (iy + 2)
        ld (wpat), a
        jp place

shadow: call scr_x
        ld de, 22
        or a
        sbc hl, de
        ld (wx), hl
        ld hl, FEET - 5
        ld (wy), hl
        ld hl, sh_t
        ld de, wn
        ld bc, 7
        ldir
        jp place
sh_t:   db 1, 44, 8, 0x80, 0, G_SOMBRA, P_SOMBRA        ; half transparent

; ---------------------------------------------------------------- the bars
; the bars are the first NHUD sprites of satbuf; only what changes is written
bars:   ld c, 0
        ld a, (f1 + O_LIFE)             ; the life shrinks towards the middle
        ld hl, satbuf + 1 * 8 + 6
        call br_s
        ld b, a
        ld a, 14 + LIFEMAX
        sub b
        ld (satbuf + 1 * 8 + 4), a
        ld a, (f2 + O_LIFE)
        ld hl, satbuf + 2 * 8 + 6
        call br_s
        ld a, (f1 + O_GAUGE)
        ld hl, satbuf + 7 * 8 + 6
        call br_g
        ld a, (f2 + O_GAUGE)
        ld hl, satbuf + 8 * 8 + 6
        call br_g
        ld a, c
        or a
        ret z
        ld a, 2                         ; both tables need it
        ld (hudd), a
        ret
; the width A of the bar whose MGX is at HL; none: out of the screen
br_s:   cp (hl)
        ret z
        ld c, 1
        ld (hl), a
        or a
        ret nz
        push hl
        ld de, 0 - 6
        add hl, de
        ld (hl), 220
        pop hl
        ret
br_g:   push af
        or a
        jr z, bg_1
        push hl
        ld de, 0 - 6
        add hl, de
        ld (hl), 205
        pop hl
bg_1:   call br_s
        inc hl
        pop af
        cp GAUGEMAX                     ; full: it blinks
        ld b, P_FORCA
        jr c, bg_2
        ld a, (frame)
        and 8
        jr z, bg_2
        ld b, P_SUPER
bg_2:   ld a, b
        cp (hl)
        ret z
        ld (hl), a
        ld c, 1
        ret
; hud0 (x, y, dots, lines, attributes, page, pattern) -> satbuf
hudinit:
        ld hl, hud0
        ld de, satbuf
        ld b, NHUD
hi_i:   push bc
        ld b, (hl)
        inc hl
        ld a, (hl)
        dec a
        ld (de), a                      ; Y
        inc de
        xor a
        ld (de), a
        inc de
        inc hl
        ld c, (hl)
        inc hl
        ld a, (hl)
        ld (de), a                      ; lines
        inc de
        inc hl
        ld a, (hl)
        ld (de), a
        inc de
        ld a, b
        ld (de), a
        inc de
        inc hl
        ld a, (hl)
        ld (de), a
        inc de
        ld a, c
        ld (de), a
        inc de
        inc hl
        ld a, (hl)
        ld (de), a
        inc de
        inc hl
        pop bc
        djnz hi_i
        ld a, 2
        ld (hudd), a
        ret
hud0:   db 120, 9, 16, 16, 0, G_KOM, P_KOM
        db 14, 12, 1, 8, 0, G_CHEIO, P_CHEIO
        db 138, 12, 1, 8, 0, G_CHEIO, P_CHEIO
        db 14, 12, LIFEMAX, 8, 0, G_VAZIO, P_VAZIO
        db 138, 12, LIFEMAX, 8, 0, G_VAZIO, P_VAZIO
        db 13, 11, LIFEMAX + 2, 10, 0, G_BRANCO, P_BRANCO
        db 137, 11, LIFEMAX + 2, 10, 0, G_BRANCO, P_BRANCO
        db 14, 206, 1, 4, 0, G_FORCA, P_FORCA
        db 178, 206, 1, 4, 0, G_FORCA, P_FORCA
        db 13, 205, GAUGEMAX + 2, 6, 0, G_FUNDO, P_FUNDO
        db 177, 205, GAUGEMAX + 2, 6, 0, G_FUNDO, P_FUNDO
        db 12, 22, 16, 16, 0, G_RYU, P_RYU
        db 28, 22, 16, 16, 0, G_RYU, P_RYU + 1
        db 212, 22, 16, 16, 0, G_KEN, P_KEN
        db 228, 22, 16, 16, 0, G_KEN, P_KEN + 1

; "n HITS", "K.O.", "SUPER!"
words:  ld ix, f1
        ld hl, 14
        call hits
        ld ix, f2
        ld hl, 164
        call hits
        ld a, (kot)
        or a
        jr z, wd_1
        ld hl, wd_ko
        jr wd_2
wd_1:   ld a, (superf)
        or a
        ret z
        ld hl, wd_su
wd_2:   ld de, wx
        ld bc, 11
        ldir
        jp place
wd_ko:  dw 88, 78
        db 5, 16, 32, 0, 0x40, G_KO, P_KO
wd_su:  dw 88, 48
        db 5, 16, 32, 0, 0x40, G_SUPERT, P_SUPERT
hits:   ld a, (ix + O_CTIME)
        or a
        ret z
        ld (wx), hl
        ld hl, 43
        ld (wy), hl
        ld hl, hi_t
        ld de, wn
        ld bc, 5
        ldir
        ld a, (ix + O_SHOWN)
        ld c, 0
hi_1:   cp 10
        jr c, hi_2
        sub 10
        inc c
        jr hi_1
hi_2:   push af
        ld a, c
        or a
        call nz, digit
        pop af
        call digit
        ld hl, (wx)
        ld de, 4
        add hl, de
        ld (wx), hl
        ld a, 3
        ld (wn), a
        ld a, G_HITS
        ld (wpg), a
        ld a, P_HITS
        ld (wpat), a
        jp place
digit:  ld l, a
        ld h, 0
        add hl, hl
        ld de, T_DIG
        add hl, de
        ld a, (hl)
        ld (wpg), a
        inc hl
        ld a, (hl)
        ld (wpat), a
        call place
        ld hl, (wx)                     ; (place moved it 16 dots)
        ld de, 0 - 4
        add hl, de
        ld (wx), hl
        ret
hi_t:   db 1, 16, 16, 0, 0

; the attributes to the hidden table
attributes:
        ld a, 2
        ld b, 28
        di
        call wreg
        ld a, 8
        ld b, 14
        call wreg
        ei
        ld de, satbuf
        ld hl, hudd
        ld a, (hl)
        or a
        jr z, at_0
        dec (hl)
        ld a, (hid)
        rlca
        or 0x40
        jr at_3
at_0:   ld e, HUDB                      ; (satbuf is on a page)
        ld a, (hid)
        rlca
        or 0x40
at_3:   di
        push af
        ld a, e
        out (VDP_CTRL), a
        pop af
        out (VDP_CTRL), a
        ei
        ld hl, (satp)
        push de
        or a
        sbc hl, de
        ld b, l
        ld a, h
        pop hl
        ld c, VDP_DATA
        inc b
        dec b
        jr z, at_2
at_1:   otir
at_2:   or a
        ret z
        dec a
        jr at_1

; ---------------------------------------------------------------- sound
; A = effect (1 ...), on the next of the three channels
sfx:    or a
        ret z
        push hl
        push de
        push bc
        dec a
        ld l, a
        ld h, 0
        add hl, hl
        ld de, T_SOM
        add hl, de
        ld e, (hl)
        inc hl
        ld d, (hl)
        ld a, (chn)
        inc a
        cp 3
        jr c, sf_1
        xor a
sf_1:   ld (chn), a
        add a, a
        ld c, a
        ld b, 0
        ld hl, psg
        add hl, bc
        ld (hl), e
        inc hl
        ld (hl), d
        pop bc
        pop de
        pop hl
        ret
sound:  ld ix, psg
        ld bc, 0xBF                     ; C = mixer, B = channel
sd_1:   ld l, (ix + 0)
        ld h, (ix + 1)
        ld a, h
        or a
        jr z, sd_0
        ld d, (hl)                      ; period, low
        inc hl
        ld a, (hl)
        inc hl
        cp 0xFF
        jr z, sd_e
        ld e, a                         ; flags and period, high
        ld a, b
        add a, a
        out (0xA0), a
        ld a, d
        out (0xA1), a
        ld a, b
        add a, a
        inc a
        out (0xA0), a
        ld a, e
        and 15
        out (0xA1), a
        ld a, b
        add a, 8
        out (0xA0), a
        ld a, (hl)
        out (0xA1), a
        inc hl
        ld d, (hl)
        inc hl
        ld (ix + 0), l
        ld (ix + 1), h
        push de
        call chbit                      ; A = 1 << channel
        pop de
        bit 7, e
        jr nz, sd_2
        ld h, a
        cpl
        and c
        ld c, a
        ld a, h
sd_2:   bit 6, e
        jr z, sd_n
        add a, a
        add a, a
        add a, a
        cpl
        and c
        ld c, a
        ld a, 6
        out (0xA0), a
        ld a, d
        out (0xA1), a
        jr sd_n
sd_e:   ld (ix + 1), 0
sd_0:   ld a, b
        add a, 8
        out (0xA0), a
        xor a
        out (0xA1), a
sd_n:   inc ix
        inc ix
        inc b
        ld a, b
        cp 3
        jr c, sd_1
        ld a, 7
        out (0xA0), a
        ld a, c
        out (0xA1), a
        ret
chbit:  ld a, b
        inc a
        cp 3
        ret c
        ld a, 4
        ret

; ---------------------------------------------------------------- animation
; HL -> the animation: steps, flags, first step (word), vx
anim_ptr:
        ld l, (ix + O_ANIM)
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
        ld e, (ix + O_ANIMS)
        ld d, (ix + O_ANIMS + 1)
        add hl, de
        ret
; HL -> the step: pose, dx (forward), dy, time, event
step_ptr:
        call anim_ptr
        inc hl
        inc hl
        ld e, (hl)
        inc hl
        ld d, (hl)
        ld l, (ix + O_STEP)
        ld h, 0
        add hl, de
        ld d, h
        ld e, l
        add hl, hl
        add hl, hl
        add hl, de
        ld de, T_STEP
        add hl, de
        ret
flags:  call anim_ptr                   ; A = the animation's flags
        inc hl
        ld a, (hl)
        ret
start:  ld (ix + O_ANIM), a             ; A = animation
        ld (ix + O_STEP), 0
        ld (ix + O_HITOK), 0
        ld e, a
        ld a, (ix + O_KIND)
        or a
        jr nz, load_time
        ld d, 0
        ld hl, an_snd
        add hl, de
        ld a, (hl)
        call sfx
load_time:
        call step_ptr
        inc hl
        inc hl
        inc hl
        ld a, (hl)
        ld (ix + O_TIME), a
        inc hl
        ld a, (hl)
        or a
        ret z
        jp event
start0: ld (ix + O_ANIM), a             ; without sound or events
        ld (ix + O_STEP), 0
        ld (ix + O_HITOK), 0
        call step_ptr
        inc hl
        inc hl
        inc hl
        ld a, (hl)
        ld (ix + O_TIME), a
        ret
an_snd: db 0, 0, 0, 0, 0, SN_PULO, SN_PULO, SN_GOLPE, SN_GOLPE_FORTE, SN_GOLPE, SN_GOLPE_FORTE, SN_GOLPE, SN_GOLPE_FORTE
        db 0, SN_GANCHO, SN_GIRO, 0, 0, SN_VITORIA, 0, SN_CARGA

; one blank of the object IX
advance:
        ld a, (ix + O_KIND)             ; on the ground he stops sliding
        or a
        jr nz, av_2
        ld a, (ix + O_ANIM)
        call down
        jr nz, av_2
        ld a, (ix + O_STEP)
        cp 5
        jr nc, av_1
av_2:   call anim_ptr
        inc hl
        inc hl
        inc hl
        inc hl
        ld a, (hl)
        or a
        jr z, av_1
        bit 0, (ix + O_MIR)
        jr nz, av_0
        neg
av_0:   ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        call addsx
        ld (ix + O_X), l
        ld (ix + O_X + 1), h
av_1:   dec (ix + O_TIME)
        ret nz
        call anim_ptr
        ld a, (ix + O_STEP)
        inc a
        cp (hl)
        jr c, av_s
        inc hl
        ld a, (hl)
        bit F_SEGURA, a
        jr nz, av_h
        bit F_VOLTA, a
        jr z, av_l
        ld a, (ix + O_KIND)
        or a
        jr nz, av_x
        ld a, (ix + O_ANIM)
        cp AN_QUEDA
        ld a, AN_PARADO
        jp start
av_x:   ld (ix + O_ON), 0
        ret
av_h:   ld (ix + O_TIME), 1
        ret
av_l:   xor a
av_s:   ld (ix + O_STEP), a
        jp load_time

; ---------------------------------------------------------------- blows
; A = the step's event: 1 fireball, 4 the Super's, others a blow:
; reach, answer, damage, stop, sound, flame
event:  dec a
        jp z, fire
        cp 3
        jp z, bigfire
        ld l, a
        ld h, 0
        ld d, h
        ld e, l
        add hl, hl
        add hl, de
        add hl, hl                      ; x 6
        ld de, blowt - 6
        add hl, de
        ld b, (hl)                      ; B = reach
        inc hl
        ld de, hdmg
        ld a, (hl)
        ld (hanim), a
        inc hl
        ld a, (hl)
        ld (hdmg), a
        inc hl
        ld a, (hl)
        ld (hstop), a
        inc hl
        ld a, (hl)
        ld (hsnd), a
        inc hl
        ld a, (hl)
        or a
        call nz, flame
        ld iy, (foe)
        call can_hit
        ret nz
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        ld e, (iy + O_X)
        ld d, (iy + O_X + 1)
        call dist
        cp b
        ret nc
        jp hurt
blowt:  db 48, AN_DANO, 6, 5, SN_ACERTO, 0              ; golpe
        db 56, AN_QUEDA, 12, 10, SN_ACERTO_FORTE, 0     ; forte
        db 0, 0, 0, 0, 0, 0
        db 54, AN_DANO, 7, 6, SN_ACERTO, 1              ; chama
        db 56, AN_QUEDA, 13, 10, SN_ACERTO_FORTE, 1     ; chamaf
; fire at the fist of IX
flame:  push bc
        ld iy, e3
        ld (iy + O_ON), 1
        ld (iy + O_PAL), PS_FOGO
        ld (iy + O_DY), 0 - 100
        ld de, 14
        call ahead
        push ix
        push iy
        pop ix
        ld a, FX_IMPACTO
        call start0
        pop ix
        ld a, SN_TIRO
        call sfx
        pop bc
        ret
; IY's column and direction: DE dots ahead of IX
ahead:  ld a, (ix + O_MIR)
        ld (iy + O_MIR), a
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        or a
        jr nz, ah_1
        sbc hl, de
        sbc hl, de
ah_1:   add hl, de
        ld (iy + O_X), l
        ld (iy + O_X + 1), h
        ret
bigfire:
        ld iy, (shot)
        ld bc, 5 * 256 + FX_RAJADA
        jr fi_1
fire:   ld iy, (shot)
        ld a, (iy + O_ON)
        or a
        ret nz
        ld bc, 1 * 256 + FX_VOO
fi_1:   ld (iy + O_ON), 1
        ld (iy + O_BHITS), b
        ld (iy + O_BWAIT), 0
        ld de, 34
        call ahead
        push ix
        push iy
        pop ix
        ld a, c
        call start0
        pop ix
        ld a, SN_TIRO
        jp sfx

; Z: the fighter IY can be hit
can_hit:
        push bc
        push ix
        push iy
        pop ix
        call flags
        pop ix
        pop bc
        and 8
        ret nz
        ld a, (kot)
        or a
        ret

; IX hits IY: hdmg, hanim, hstop, hsnd
hurt:   ld a, (iy + O_ANIM)             ; still reeling: one more in a row
        cp AN_DANO
        ld a, 1
        jr nz, hu_1
        add a, (iy + O_COMBO)
hu_1:   ld (iy + O_COMBO), a
        cp 2
        jr c, hu_2
        ld (ix + O_SHOWN), a
        ld (ix + O_CTIME), 90
hu_2:   ld (ix + O_HITOK), 1
        ld a, (ix + O_GAUGE)
        add a, 6
        cp GAUGEMAX
        jr c, hu_3
        ld a, GAUGEMAX
hu_3:   ld (ix + O_GAUGE), a
        ld a, (iy + O_GAUGE)
        add a, 3
        cp GAUGEMAX
        jr c, hu_4
        ld a, GAUGEMAX
hu_4:   ld (iy + O_GAUGE), a
        ld (iy + O_FLASH), 5
        ld a, (hstop)
        ld (stopt), a
        ld a, (ix + O_MIR)              ; he looks at the blow
        xor 1
        ld (iy + O_MIR), a
        ld a, (hsnd)
        call sfx
        ; a spark between them
        ld a, (sparkn)
        xor 1
        ld (sparkn), a
        push iy
        pop de
        ld iy, e1
        jr z, hu_5
        ld iy, e2
hu_5:   push ix
        push de
        pop ix
        ld de, 14
        call ahead
        pop ix
        ld (iy + O_ON), 1
        push ix
        push iy
        pop ix
        ld a, FX_FAISCA
        call start0
        ; damage
        ld ix, (victim)
        ld a, (hdmg)
        ld b, a
        ld a, (ix + O_LIFE)
        sub b
        jr z, hu_d
        jr nc, hu_6
hu_d:   xor a
        ld (ix + O_LIFE), a
        ld a, 250
        ld (kot), a
        ld a, 24
        ld (stopt), a
        ld a, SN_KO
        call sfx
        ld a, AN_DERROTA
        jr hu_7
hu_6:   ld (ix + O_LIFE), a
        ld a, (hanim)
hu_7:   call start0
        pop ix
        ret

; ---------------------------------------------------------------- the fight
reset:  ld hl, objs
        ld de, f1
        ld bc, 7 * OSIZE
        ldir
        call hudinit
        ld a, CAM_MAX / 2
        ld (cam), a
        ld (camn), a
        ld a, 0xFF
        ld (places + 1), a
        ld (places + 3), a
        xor a
        ld (kot), a
        ld (superf), a
        ld (stopt), a
        ld (aipos), a
        ld a, 40
        ld (aitime), a
        ret

logic:  ld hl, fart
        dec (hl)
        jr nz, lg_1
        ld (hl), FARRATE
        ld a, (farn)
        inc a
        cp NFAR
        jr c, lg_0
        xor a
lg_0:   ld (farn), a
lg_1:   ld a, (kot)
        or a
        jr z, lg_2
        dec a
        ld (kot), a
        jp z, reset
lg_2:   ld a, (stopt)                   ; a hit stop: only the sparks move
        or a
        jr z, lg_3
        dec a
        ld (stopt), a
        ld a, (pend)
        ld hl, hit2
        or (hl)
        ld (pend), a
        jp effects
lg_3:   ld a, (superf)                  ; a Super opens: only he moves
        or a
        jr z, lg_4
        dec a
        ld (superf), a
        ld ix, (superw)
        call against
        call advance
        jp effects
lg_4:   ld a, (pend)
        ld hl, hit2
        or (hl)
        ld (hl), a
        xor a
        ld (pend), a
        ld ix, f1
        call against
        ld iy, f2
        call face
        call player
        call advance
        ld ix, f2
        call against
        ld iy, f1
        call face
        call robot
        call advance
        call bodies
        call pump
        ld ix, f1
        call inside
        ld ix, f2
        call inside
        call bodies
        ld ix, f1
        call inside
        ld ix, f2
        call inside
        call camera
        call pump
        ld hl, f2
        ld (victim), hl
        ld ix, s1
        ld iy, f1
        call ball
        ld hl, f1
        ld (victim), hl
        ld ix, s2
        ld iy, f2
        call ball
        call clash
effects:
        ld ix, e1
        call ef_1
        ld ix, e2
        call ef_1
        ld ix, e3
        call ef_1
        ld ix, f1
        call ef_2
        ld ix, f2
ef_2:   ld a, (ix + O_CTIME)
        or a
        jr z, ef_3
        dec (ix + O_CTIME)
ef_3:   ld a, (ix + O_FLASH)
        or a
        ret z
        dec (ix + O_FLASH)
        ret
ef_1:   ld a, (ix + O_ON)
        or a
        ret z
        jp advance

; the other fighter and the fireball of IX
against:
        ld a, (ix + O_ME)
        or a
        ld hl, f2
        ld de, s1
        jr z, ag_1
        ld hl, f1
        ld de, s2
ag_1:   ld (foe), hl
        ld (victim), hl
        ld (shot), de
        ret

camera: ld hl, (f1 + O_X)
        ld de, (f2 + O_X)
        add hl, de
        srl h
        rr l
        ld de, 128
        or a
        sbc hl, de
        jr nc, cm_2
        ld hl, 0
cm_2:   ld de, CAM_MAX
        push hl
        or a
        sbc hl, de
        pop hl
        jr c, cm_3
        ex de, hl
cm_3:   ld a, (cam)
        ld b, a
        ld a, l
        sub b
        ret z
        jr c, cm_4
        cp 3
        jr c, cm_5
        ld a, 3
        jr cm_5
cm_4:   cp 0 - 3
        jr nc, cm_5
        ld a, 0 - 3
cm_5:   add a, b
        ld (camn), a
        ret

dist:   or a                            ; A = min(255, |HL - DE|)
        sbc hl, de
        jr nc, ds_1
        ex de, hl
        ld hl, 0
        or a
        sbc hl, de
ds_1:   ld a, h
        or a
        ld a, l
        ret z
        ld a, 255
        ret

; how high IX is: A = lines over the floor
height: call step_ptr
        inc hl
        inc hl
        ld a, (hl)
        neg
        ret
; bodies do not go through each other, unless one is over the other or down
bodies: ld a, (f1 + O_ANIM)
        call down
        ret z
        ld a, (f2 + O_ANIM)
        call down
        ret z
        ld ix, f1
        call height
        push af
        ld ix, f2
        call height
        pop bc
        sub b
        jr nc, bo_1
        neg
bo_1:   cp 58
        ret nc
        ld hl, (f2 + O_X)
        ld de, (f1 + O_X)
        push hl
        push de
        call dist
        pop de
        pop hl
        cp BODY
        ret nc
        neg
        add a, BODY + 1
        srl a
        ld c, a
        ld b, 0                         ; BC = what each one gives way
        or a
        sbc hl, de                      ; which side?
        jr c, bo_2
        ld hl, (f1 + O_X)
        or a
        sbc hl, bc
        ld (f1 + O_X), hl
        ld hl, (f2 + O_X)
        add hl, bc
        ld (f2 + O_X), hl
        ret
bo_2:   ld hl, (f1 + O_X)
        add hl, bc
        ld (f1 + O_X), hl
        ld hl, (f2 + O_X)
        or a
        sbc hl, bc
        ld (f2 + O_X), hl
        ret
down:   cp AN_QUEDA
        ret z
        cp AN_DERROTA
        ret

; IX a fireball of the fighter IY, against (victim)
ball:   ld a, (ix + O_ON)
        or a
        ret z
        ld a, (ix + O_BWAIT)
        or a
        jr z, bl_0
        dec (ix + O_BWAIT)
        ret
bl_0:   call advance
        ld a, (ix + O_ANIM)
        cp FX_IMPACTO
        ret z
        call scr_x
        ld de, 60
        add hl, de
        ld de, 376
        or a
        sbc hl, de
        jr c, bl_1
        ld (ix + O_ON), 0
        ret
bl_1:   push iy
        ld iy, (victim)
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        ld e, (iy + O_X)
        ld d, (iy + O_X + 1)
        call dist
        cp 26
        jr nc, bl_n
        call can_hit
        jr nz, bl_n
        ld hl, 0 * 256 + 10             ; one fireball: 10
        ld a, (ix + O_ANIM)
        cp FX_RAJADA
        jr nz, bl_2
        ld l, 6                         ; the Super: five hits, the last one fells
bl_2:   ld a, l
        ld (hdmg), a
        ld a, 6
        ld (hstop), a
        ld a, SN_EXPLOSAO
        ld (hsnd), a
        ld b, AN_DANO
        ld (ix + O_BWAIT), 4
        dec (ix + O_BHITS)
        jr nz, bl_3
        ld a, (ix + O_ANIM)
        cp FX_RAJADA
        jr nz, bl_4
        ld b, AN_QUEDA
bl_4:   push bc
        ld a, FX_IMPACTO
        call start0
        pop bc
        ld (ix + O_BWAIT), 0
bl_3:   ld a, b
        ld (hanim), a
        pop ix                          ; the owner hits
        push ix
        call hurt
bl_n:   pop iy
        ret

; two fireballs that meet; the Super's goes on
clash:  ld a, (s1 + O_ON)
        ld b, a
        ld a, (s2 + O_ON)
        and b
        ret z
        ld a, (s1 + O_ANIM)
        cp FX_IMPACTO
        ret z
        ld a, (s2 + O_ANIM)
        cp FX_IMPACTO
        ret z
        ld hl, (s1 + O_X)
        ld de, (s2 + O_X)
        call dist
        cp 24
        ret nc
        ld a, SN_EXPLOSAO
        call sfx
        ld ix, s1
        call cs_1
        ld ix, s2
cs_1:   ld a, (ix + O_ANIM)
        cp FX_RAJADA
        ret z
        ld a, FX_IMPACTO
        jp start0

; IX looks at IY, when free
face:   call flags
        bit F_LIVRE, a
        ret z
        ld l, (iy + O_X)
        ld h, (iy + O_X + 1)
        ld e, (ix + O_X)
        ld d, (ix + O_X + 1)
        or a
        sbc hl, de
        ret z
        ld a, 1
        jr nc, fc_1
        xor a
fc_1:   ld (ix + O_MIR), a
        ret

inside: ld a, (cam)
        ld l, a
        ld h, 0
        ld de, 26
        add hl, de
        ex de, hl
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        push hl
        or a
        sbc hl, de
        pop hl
        bit 7, h
        jr nz, in_1
        jr c, in_1
        ld hl, 256 - 26 - 18
        add hl, de
        ex de, hl
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        push hl
        or a
        sbc hl, de
        pop hl
        ret c
in_1:   ld (ix + O_X), e
        ld (ix + O_X + 1), d
        ret

; the winner, once free, celebrates
winner: call flags
        bit F_LIVRE, a
        ret z
        ld a, (ix + O_LIFE)
        or a
        ret z
        ld a, AN_VITORIA
        jp start
; the Super: with the gauge full
super:  ld (ix + O_GAUGE), 0
        ld a, 48
        ld (superf), a
        ld (superw), ix
        ld iy, e3
        ld (iy + O_ON), 1
        ld (iy + O_PAL), 0x40
        ld (iy + O_DY), 0 - 56
        ld de, 4
        call ahead
        push ix
        push iy
        pop ix
        ld a, FX_AURA
        call start0
        pop ix
        ld a, AN_SUPER
        jp start

player: ld a, (kot)
        or a
        jr nz, winner
        call flags
        bit F_LIVRE, a
        jr nz, pl_1
        ld a, (ix + O_ANIM)
        cp AN_ABAIXAR
        jr z, pl_c
        call cancels                    ; a blow that landed: into a special
        ret nz
        ld a, (hit2)
        bit 7, a
        jr nz, pl_s
        and 0x70
        ret z
        ld a, (hit2)
        rrca
        rrca
        rrca
        rrca
        ld hl, blows + 4
        ld c, 3
        jr pl_2
pl_s:   ld a, (ix + O_GAUGE)
        cp GAUGEMAX
        ret c
        jr super
pl_c:   ld a, (hit2)                    ; crouching: low blows
        bit 0, a
        ld b, AN_SOCO_BAIXO
        jp nz, pl_go
        bit 1, a
        ld b, AN_RASTEIRA
        jp nz, pl_go
        ld a, (hold)
        bit 3, a
        ret nz
        ld a, AN_LEVANTAR
        jp start
pl_1:   ld a, (hit2)
        bit 7, a
        call nz, pl_s
        ld a, (superf)
        or a
        ret nz
        ld a, (hit2)
        ld hl, blows
        ld c, 7
pl_2:   rrca
        ld b, (hl)
        jr c, pl_go
        inc hl
        dec c
        jr nz, pl_2
        call flags
        bit F_LIVRE, a
        ret z
        ld a, (hit)
        bit 7, a
        ld b, AN_VITORIA
        jr nz, pl_go
        ld a, (hold)
        ld c, a
        bit 2, c
        jr z, pl_3
        ld b, AN_PULO
        ld a, (ix + O_MIR)
        inc a
        and c
        jr z, pl_go
        ld b, AN_MORTAL
        jr pl_go
pl_3:   bit 3, c
        ld b, AN_ABAIXAR
        jr nz, pl_go
        ld b, AN_PARADO
        ld a, c
        and 3
        jr z, pl_l
        cp 3
        jr z, pl_l
        ld b, AN_FRENTE
        ld a, (ix + O_MIR)
        inc a
        and c
        jr nz, pl_l
        ld b, AN_TRAS
pl_l:   ld a, (ix + O_ANIM)
        cp b
        ret z
pl_go:  ld a, b
        jp start
blows:  db AN_SOCO, AN_CHUTE, AN_SOCO_FORTE, AN_CHUTE_FORTE, AN_HADOUKEN, AN_SHORYUKEN, AN_TATSUMAKI
; Z: IX is in a normal blow that landed
cancels:
        ld a, (ix + O_ANIM)
        cp AN_SOCO
        jr c, cn_n
        cp AN_RASTEIRA + 1
        jr nc, cn_n
        ld a, (ix + O_HITOK)
        dec a
        ret
cn_n:   or 1
        ret

; Ken by himself: a list of (animation, blanks); K stops him
robot:  ld a, (kot)
        or a
        jp nz, winner
        ld a, (hit)
        bit 6, a
        jr z, rb_1
        ld a, (aion)
        xor 1
        ld (aion), a
rb_1:   call cancels
        jr nz, rb_4
        ld (ix + O_HITOK), 2            ; one time in four he goes on
        ld a, (frame)
        and 3
        ret nz
        ld b, AN_SHORYUKEN
        jp pl_go
rb_4:   call flags
        bit F_LIVRE, a
        ret z
        ld a, (aion)
        or a
        ld b, AN_PARADO
        jp z, pl_l
        ld hl, aitime
        ld a, (hl)
        or a
        jr z, rb_2
        dec (hl)
        ret
rb_2:   ld a, (ix + O_GAUGE)
        cp GAUGEMAX
        jp nc, super
        ld a, (aipos)
        ld e, a
        ld d, 0
        ld hl, plan
        add hl, de
        ld a, (hl)
        cp 0xFF
        jr nz, rb_3
        xor a
        ld (aipos), a
        jr rb_2
rb_3:   inc hl
        ld c, (hl)
        ld b, a
        ld a, e
        add a, 2
        ld (aipos), a
        ld a, c
        ld (aitime), a
        jp pl_l
plan:   db AN_PARADO, 40, AN_HADOUKEN, 0, AN_PARADO, 30, AN_FRENTE, 45, AN_SOCO, 0, AN_PARADO, 12, AN_CHUTE_FORTE, 0
        db AN_PARADO, 20, AN_SHORYUKEN, 0, AN_PARADO, 25, AN_TRAS, 60, AN_HADOUKEN, 0, AN_PARADO, 20, AN_MORTAL, 0
        db AN_PARADO, 15, AN_RASTEIRA, 0, AN_PARADO, 20, AN_TATSUMAKI, 0, AN_PARADO, 30, AN_TRAS, 50, AN_SOCO_FORTE, 0
        db AN_PARADO, 15, AN_PULO, 0, AN_PARADO, 20, AN_CHUTE, 0, 0xFF

; ---------------------------------------------------------------- keys
row:    ld b, a
        in a, (0xAA)
        and 0xF0
        or b
        out (0xAA), a
        in a, (0xA9)
        cpl
        ret
; the table: row, mask, bit of the result
keys:   ld hl, kt1
        call scan
        ld hl, (hold)                   ; L = hold, H = hit
        ld a, l
        cpl
        and c
        ld h, a
        ld l, c
        ld (hold), hl
        ld hl, kt2
        call scan
        ld hl, (hold2)
        ld a, l
        cpl
        and c
        ld h, a
        ld l, c
        ld (hold2), hl
        ret
scan:   ld c, 0
kb_1:   ld a, (hl)
        cp 0xFF
        ret z
        inc hl
        call row
        and (hl)
        inc hl
        jr z, kb_2
        ld a, (hl)
        or c
        ld c, a
kb_2:   inc hl
        jr kb_1
kt1:    db 8, 0x10, 1, 8, 0x80, 2, 8, 0x20, 4, 8, 0x40, 8, 8, 0x01, 16, 4, 0x08, 32, 4, 0x01, 64, 3, 0x10, 128, 0xFF
kt2:    db 5, 0x80, 1, 5, 0x20, 2, 2, 0x40, 4, 5, 0x01, 8, 3, 0x01, 16, 5, 0x08, 32, 2, 0x80, 64, 3, 0x02, 128, 0xFF

victim:     equ 0xC04A          ; 2: who gets a blow or a fireball
objs:   dw 190                          ; Ryu
        db 1, AN_PARADO, 0, 1
        dw T_P_RYU, T_A_RYU
        db 1, 0, 0, LIFEMAX, 0, 0, 0, 0, 0, 0, 0xFF, PS_RYU, 0, 0, 0, 0
        ds 6, 0
        dw 320                          ; Ken
        db 0, AN_PARADO, 0, 1
        dw T_P_KEN, T_A_KEN
        db 1, 0, 0, LIFEMAX, 0, 0, 0, 0, 0, 0, 0xFF, PS_KEN, 0, 0, 0, 1
        ds 6, 0
        dw 0                            ; his fireball
        db 0, 0, 0, 1
        dw T_P_FX, T_A_FX
        db 0, 0 - 60, 1, 0, 0, 0, 0, 0, 0, 0, 0, PS_FX, 0, 0, 0, 0
        ds 6, 0
        dw 0
        db 0, 0, 0, 1
        dw T_P_FX, T_A_FX
        db 0, 0 - 60, 1, 0, 0, 0, 0, 0, 0, 0, 0, PS_FOGO, 0, 0, 0, 0
        ds 6, 0
        dw 0                            ; sparks
        db 0, 0, 0, 1
        dw T_P_FX, T_A_FX
        db 0, 0 - 64, 1, 0, 0, 0, 0, 0, 0, 0, 0, PS_HUD, 0, 0, 0, 0
        ds 6, 0
        dw 0
        db 0, 0, 0, 1
        dw T_P_FX, T_A_FX
        db 0, 0 - 64, 1, 0, 0, 0, 0, 0, 0, 0, 0, PS_HUD, 0, 0, 0, 0
        ds 6, 0
        dw 0                            ; aura, flames
        db 0, 0, 0, 1
        dw T_P_FX, T_A_FX
        db 0, 0 - 56, 1, 0, 0, 0, 0, 0, 0, 0, 0, PS_HUD, 0, 0, 0, 0
        ds 6, 0

; ---------------------------------------------------------------- set-up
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
vi_2:   ld a, 15                        ; 4 MB?
        call at_bank
        ld a, 0xA5
        out (VDP_DATA), a
        xor a
        call at_bank
        ld a, 0x3C
        out (VDP_DATA), a
        ld a, 15
        ld b, 28
        call wreg
        xor a
        out (VDP_CTRL), a
        out (VDP_CTRL), a
        ex (sp), hl
        ex (sp), hl
        in a, (VDP_DATA)
        cp 0xA5
        ld hl, msg_vram
        jp nz, stop
        ld b, 16                        ; palette
        xor a
        call wreg
        ld hl, T_PAL
        ld bc, VDP_PAL
        otir
        otir
        otir
        ; the VRAM pages of the ROM: bank 2 on
        ld hl, T_UP
        ld b, (hl)
        ld c, 2
vi_3:   inc hl
        push hl
        push bc
        ld a, (hl)
        push af
        rrca
        rrca
        rrca
        rrca
        and 15
        ld b, 28
        call wreg
        pop af
        and 15
        ld b, 14
        call wreg
        xor a
        out (VDP_CTRL), a
        ld a, 0x40
        out (VDP_CTRL), a
        ld a, c
        ld (0x7000), a
        ld hl, 0x8000
        ld c, VDP_DATA
        ld a, 64
        ld b, 0
vi_4:   otir
        dec a
        jr nz, vi_4
        ld a, 1
        ld (0x7000), a
        pop bc
        pop hl
        inc c
        ld a, c
        cp 2 + 4                        ; the Super's background is there: show it
        jr nz, vi_5
        push bc
        ld a, 0x5F
        ld b, 2
        call wreg
        ld a, 0x40
        ld b, 1
        call wreg
        pop bc
vi_5:   djnz vi_3
        xor a
        ld b, 28
        call wreg
        xor a
        ld b, 14
        call wreg
        xor a
        ld b, 15
        jp wreg
at_bank:
        ld b, 28
        call wreg
        xor a
        ld b, 14
        call wreg
        xor a
        out (VDP_CTRL), a
        ld a, 0x40
        out (VDP_CTRL), a
        ret
; R#6 twice: openMSX's fork sets the pattern base for Sprite Mode 3 only when
; R#6 changes after SP3
regs:   db 1, 0x00, 0, 0x0E, 2, 0x5F, 5, 0x03, 6, 0x7F, 6, 0x00, 7, 0x00, 8, 0x0A, 9, 0x80, 11, 0x04, 15, 0, 18, 0, 23, 0, 25, 0, 26, 0, 27, 0, 28, 0, 29, 0x21, 30, 0, 45, 0, 0xFF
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
        db "LUTA: V9968 not found.", 0
msg_vram:
        db "LUTA: it needs a V9968 with 4 MB.", 0
bank0_end:
        ds 0x8000 - bank0_end, 0xFF
