; SPDX-License-Identifier: MIT
; Copyright (c) 2026 Alex Moncks
; ============================================================================
; lutador.asm - animation tester for sprite fighters in SCREEN 8 on a V9968
; with 4 MB (ASCII16 MegaROM made by conv.py; no geo3d needed)
;
; VRAM bank 0: lines 0 and 256 the two pictures, 512 the scenery, 724 the
; names of the animations. Banks 1-15: the poses, colour 0 transparent.
; Every vertical blank: show the picture just drawn; on the other one put the
; scenery back behind each fighter (HMMM) and draw the new poses with LRMM +
; TIMP at 1:1: with DIX the destination runs left while the source runs right,
; which mirrors (LMMM turns both, so it cannot).
; R#30 (banks of the commands) changes only while CE = 0.
; ============================================================================
        include "out/inc/equ.asm"
VDP_DATA:   equ PORT_BASE
VDP_CTRL:   equ PORT_BASE + 1
VDP_PAL:    equ PORT_BASE + 2
VDP_IND:    equ PORT_BASE + 3
VDP_PORT4:  equ PORT_BASE + 4
FLOOR:      equ 200
; RAM
my_slot:    equ 0xC000
frame:      equ 0xC001          ; 2: pictures shown
late:       equ 0xC003          ; 2: blanks missed
pg:         equ 0xC005          ; page being drawn
paused:     equ 0xC006
stepreq:    equ 0xC007
keyold:     equ 0xC008
keynew:     equ 0xC009
keyrep:     equ 0xC00A
cmdbuf:     equ 0xC010          ; 15
rects:      equ 0xC020          ; [page][fighter] x, y, w, h (w = 0: nothing)
; fighters: IX
F_X:        equ 0               ; 2
F_MIR:      equ 2
F_ANIM:     equ 3
F_STEP:     equ 4
F_TIME:     equ 5
F_TAB:      equ 6               ; 2: pose table
F_RECT:     equ 8               ; offset in the page's rects
F_SEL:      equ 9               ; the animation chosen (F_ANIM: the one playing)
f1:         equ 0xC040
f2:         equ 0xC050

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
        ld bc, 0xFF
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
        ld ix, f1
        ld hl, T_POSE1
        ld (f1 + F_TAB), hl
        ld hl, T_POSE2
        ld (f2 + F_TAB), hl
        ld hl, 88
        ld (f1), hl
        ld hl, 172
        ld (f2), hl
        ld a, 1
        ld (f2 + F_MIR), a
        ld a, 8
        ld (f2 + F_RECT), a
        call anim_start
        ld ix, f2
        call anim_start
        ld a, 1
        ld (pg), a
        in a, (VDP_CTRL)                ; forget old blanks

main:   call wait_ce
        ; a blank already gone by: late
        in a, (VDP_CTRL)
        rlca
        jr nc, mn_w
        ld hl, (late)
        inc hl
        ld (late), hl
        jr mn_v
mn_w:   in a, (VDP_CTRL)
        rlca
        jr nc, mn_w
mn_v:   ld a, (pg)                      ; show it: R#2 = page * 32 + 1Fh
        rrca
        rrca
        rrca
        or 0x1F
        ld b, 2
        call wreg
        ld a, (pg)
        xor 1
        ld (pg), a
        ld hl, (frame)
        inc hl
        ld (frame), hl
        call keys
        ld ix, f1
        call advance
        ld ix, f2
        call advance
        xor a
        ld (stepreq), a
        ld ix, f1
        call restore
        ld ix, f2
        call restore
        call label
        ld ix, f2
        call draw
        ld ix, f1
        call draw
        jr main

wreg:   out (VDP_CTRL), a
        ld a, b
        or 0x80
        out (VDP_CTRL), a
        ret
wait_ce:                                ; leaves R#15 = 0
        ld a, 2
        ld b, 15
        call wreg
wc_1:   in a, (VDP_CTRL)
        rrca
        jr c, wc_1
        xor a
        ld b, 15
        jr wreg
issue:  call wait_ce                    ; R#32-R#46 from cmdbuf
        ld a, 32
        out (VDP_CTRL), a
        ld a, 0x80 + 17
        out (VDP_CTRL), a
        ld hl, cmdbuf
        ld bc, 15 * 256 + VDP_IND
        otir
        ret

; IX fighter -> HL its box on the page being drawn
box_of: ld a, (pg)
        add a, a
        add a, a
        add a, (ix + F_RECT)
        ld hl, rects
        add a, l
        ld l, a
        ret

restore:
        call box_of
        ld a, (hl)
        ld (cmdbuf + 0), a              ; SX
        ld (cmdbuf + 4), a              ; DX
        inc hl
        ld a, (hl)
        ld (cmdbuf + 2), a
        ld (cmdbuf + 6), a
        inc hl
        ld a, (hl)
        or a
        ret z
        ld (cmdbuf + 8), a
        inc hl
        ld a, (hl)
        ld (cmdbuf + 10), a
        call bank0
        ld a, 2
        ld (cmdbuf + 3), a              ; from line 512
        ld a, (pg)
        ld (cmdbuf + 7), a
        xor a
        ld (cmdbuf + 1), a
        ld (cmdbuf + 5), a
        ld (cmdbuf + 9), a
        ld (cmdbuf + 11), a
        ld (cmdbuf + 12), a
        ld (cmdbuf + 13), a
        ld a, 0xD0                      ; HMMM
        ld (cmdbuf + 14), a
        jp issue
bank0:  call wait_ce
        xor a
        ld b, 30
        jp wreg

label:  call bank0                      ; the name of fighter 1's animation
        ld a, (f1 + F_SEL)
        ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        ld d, h
        ld e, l
        add hl, hl
        add hl, de                      ; x 12
        ld de, 724
        add hl, de
        ld (cmdbuf + 2), hl
        ld hl, 0
        ld (cmdbuf + 0), hl
        ld l, 8
        ld (cmdbuf + 4), hl
        ld a, 4
        ld (cmdbuf + 6), a
        ld a, (pg)
        ld (cmdbuf + 7), a
        ld hl, 128
        ld (cmdbuf + 8), hl
        ld l, 12
        ld (cmdbuf + 10), hl
        ld hl, 0
        ld (cmdbuf + 12), hl
        ld a, 0xD0
        ld (cmdbuf + 14), a
        jp issue

; ---------------------------------------------------------------- animation
; HL -> the 4 bytes of the fighter's animation: steps, once, first step (word)
anim_ptr:
        ld l, (ix + F_ANIM)
        ld h, 0
        add hl, hl
        add hl, hl
        ld de, T_ANIM
        add hl, de
        ret
; HL -> the 5 bytes of the present step: pose (word), dx, dy, time
step_ptr:
        call anim_ptr
        inc hl
        inc hl
        ld e, (hl)
        inc hl
        ld d, (hl)
        ld l, (ix + F_STEP)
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
anim_start:
        ld (ix + F_STEP), 0
load_time:
        call step_ptr
        inc hl
        inc hl
        inc hl
        inc hl
        ld a, (hl)
        ld (ix + F_TIME), a
        ret
advance:
        ld a, (stepreq)
        or a
        jr nz, ad_1
        ld a, (paused)
        or a
        ret nz
        dec (ix + F_TIME)
        ret nz
ad_1:   call anim_ptr
        ld a, (ix + F_STEP)
        inc a
        cp (hl)
        jr c, ad_2
        inc hl
        ld a, (hl)
        or a
        jr z, ad_4
        ld (ix + F_ANIM), 0             ; "uma": the first animation once, and
        jr ad_3                         ; then the chosen one again
ad_4:   ld a, (ix + F_SEL)
        ld (ix + F_ANIM), a
ad_3:   xor a
ad_2:   ld (ix + F_STEP), a
        jr load_time

; ---------------------------------------------------------------- a pose
draw:   call step_ptr
        ld e, (hl)
        inc hl
        ld d, (hl)
        inc hl
        ld c, (hl)                      ; C = dx, B = dy
        inc hl
        ld b, (hl)
        ex de, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ld e, (ix + F_TAB)
        ld d, (ix + F_TAB + 1)
        add hl, de
        push hl
        pop iy                          ; IY -> bank, sx, sy, w, h, ax, ay
        ; y0 = FLOOR + dy - ay, clipped above and below
        ld l, b
        ld a, b
        rlca
        sbc a, a
        ld h, a
        ld de, FLOOR
        add hl, de
        ld e, (iy + 7)
        ld d, 0
        or a
        sbc hl, de                      ; HL = y0
        ld b, (iy + 5)                  ; B = lines
        ld e, (iy + 2)
        ld d, (iy + 3)                  ; DE = SY
        bit 7, h
        jr z, dr_1
        ld a, l                         ; above the top: skip -y0 lines
        neg
        cp b
        jp nc, dr_none
        push af
        add a, e
        ld e, a
        jr nc, dr_0
        inc d
dr_0:   pop af
        ld c, a
        ld a, b
        sub c
        ld b, a
        ld c, (iy + 0)                  ; (C is reloaded below)
        call reload_dx
        ld l, 0
dr_1:   ld (cmdbuf + 2), de
        ld a, l
        cp 212
        jp nc, dr_none
        ld (cmdbuf + 6), a              ; DY
        add a, b
        jr c, dr_2
        cp 213
        jr c, dr_3
dr_2:   ld a, 212
        sub l
        ld b, a
dr_3:   ld a, b
        ld (cmdbuf + 10), a             ; NY
        ; x: left column on the screen, in HL
        bit 0, (ix + F_MIR)
        ld l, c
        jr z, dr_4
        ld a, c
        neg
        ld l, a
dr_4:   ld a, l
        rlca
        sbc a, a
        ld h, a
        ld e, (ix + F_X)
        ld d, (ix + F_X + 1)
        add hl, de
        ld a, (iy + 6)                  ; not mirrored: - ax
        bit 0, (ix + F_MIR)
        jr z, dr_5
        ld a, (iy + 4)                  ; mirrored: - (w - 1 - ax)
        dec a
        sub (iy + 6)
dr_5:   ld e, a
        rlca
        sbc a, a
        ld d, 0
        bit 0, (ix + F_MIR)
        jr z, dr_6
        ld d, a
dr_6:   or a
        sbc hl, de                      ; HL = x0
        ld c, (iy + 4)                  ; C = width, B = columns cut at the left
        ld b, 0
        bit 7, h
        jr z, dr_7
        inc h
        jp nz, dr_none
        ld a, l
        neg
        jp z, dr_none
        cp c
        jp nc, dr_none
        ld b, a
        ld a, c
        sub b
        ld c, a
        ld hl, 0
dr_7:   ld a, h
        or a
        jp nz, dr_none
        ld e, 0                         ; E = columns cut at the right
        ld a, l
        add a, c
        jr nc, dr_8
        jr z, dr_8
        ld e, a
        ld a, c
        sub e
        ld c, a
dr_8:   ld a, l
        push af                         ; box: x, y, w, h
        push bc
        push de
        call box_of
        pop de
        pop bc
        pop af
        ld (hl), a
        inc hl
        ld d, a
        ld a, (cmdbuf + 6)
        ld (hl), a
        inc hl
        ld (hl), c
        inc hl
        ld a, (cmdbuf + 10)
        ld (hl), a
        ld a, c
        ld (cmdbuf + 8), a              ; NX
        bit 0, (ix + F_MIR)
        jr nz, dr_9
        ld a, d
        ld (cmdbuf + 4), a              ; DX = x0
        ld a, (iy + 1)
        add a, b                        ; SX + what the left edge cuts
        ld (cmdbuf + 0), a
        xor a
        jr dr_a
dr_9:   ld a, d
        add a, c
        dec a
        ld (cmdbuf + 4), a              ; DX = the right column, going left
        ld a, (iy + 1)
        add a, e                        ; SX + what the right edge cuts
        ld (cmdbuf + 0), a
        ld a, 4                         ; DIX
dr_a:   ld (cmdbuf + 13), a
        xor a
        ld (cmdbuf + 1), a
        ld (cmdbuf + 5), a
        ld (cmdbuf + 9), a
        ld (cmdbuf + 11), a
        ld (cmdbuf + 12), a             ; CLR = 0: outside the window, transparent
        ld a, (pg)
        ld (cmdbuf + 7), a
        ld a, 0x38                      ; LRMM, TIMP
        ld (cmdbuf + 14), a
        call wait_ce
        ld a, (iy + 0)
        ld b, 30
        call wreg                       ; from the pose's bank to bank 0
        jp issue
dr_none:
        call box_of
        inc hl
        inc hl
        ld (hl), 0
        ret
; C = dx of the present step again; keeps B, DE
reload_dx:
        push de
        call step_ptr
        inc hl
        inc hl
        ld c, (hl)
        pop de
        ret

; ---------------------------------------------------------------- keys
; bits: 0 left, 1 right, 2 up, 3 down, 4 space, 5 M, 6 N
row:    ld b, a
        in a, (0xAA)
        and 0xF0
        or b
        out (0xAA), a
        in a, (0xA9)
        cpl
        ret
keys:   ld a, 8
        call row
        ld c, 0
        bit 4, a
        jr z, ky_1
        set 0, c
ky_1:   bit 7, a
        jr z, ky_2
        set 1, c
ky_2:   bit 5, a
        jr z, ky_3
        set 2, c
ky_3:   bit 6, a
        jr z, ky_4
        set 3, c
ky_4:   bit 0, a
        jr z, ky_5
        set 4, c
ky_5:   ld a, 4
        call row
        bit 2, a
        jr z, ky_6
        set 5, c
ky_6:   bit 3, a
        jr z, ky_7
        set 6, c
ky_7:   ld a, (keyold)
        cpl
        and c
        ld e, a                         ; E = just pressed
        ld a, c
        ld (keyold), a
        ld hl, (f1)
        bit 0, c
        jr z, ky_8
        ld a, l
        cp 3
        jr c, ky_8
        dec hl
        dec hl
ky_8:   bit 1, c
        jr z, ky_9
        ld a, l
        cp 253
        jr nc, ky_9
        inc hl
        inc hl
ky_9:   ld (f1), hl
        ld a, (f1 + F_SEL)
        bit 2, e
        jr z, ky_a
        inc a
        cp NANIM
        jr c, ky_c
        xor a
        jr ky_c
ky_a:   bit 3, e
        jr z, ky_d
        or a
        jr nz, ky_b
        ld a, NANIM
ky_b:   dec a
ky_c:   ld (f1 + F_SEL), a
        ld (f2 + F_SEL), a
        ld (f1 + F_ANIM), a
        ld (f2 + F_ANIM), a
        push de
        ld ix, f1
        call anim_start
        ld ix, f2
        call anim_start
        pop de
ky_d:   bit 4, e
        jr z, ky_e
        ld a, (paused)
        xor 1
        ld (paused), a
ky_e:   bit 5, e
        jr z, ky_f
        ld hl, f1 + F_MIR
        ld a, (hl)
        xor 1
        ld (hl), a
ky_f:   bit 6, e
        ret z
        ld a, 1                         ; N: pause and one step
        ld (paused), a
        ld (stepreq), a
        ret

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
        ld a, 0x11                      ; EPAL, HS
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
        cp PAGES1 + 2                   ; the scenery is there: show it meanwhile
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
        ld a, 51                        ; LRMM: the whole bank, 1:1
        out (VDP_CTRL), a
        ld a, 0x80 + 17
        out (VDP_CTRL), a
        ld hl, window
        ld bc, 8 * 256 + VDP_IND
        otir
        ld a, 47
        out (VDP_CTRL), a
        ld a, 0x80 + 17
        out (VDP_CTRL), a
        ld b, 4
        otir
        ld hl, copybg
        call vi_c
        ld hl, copybg
        call vi_c
        jp wait_ce
vi_c:   ld de, cmdbuf                   ; the scenery to both pictures
        ld bc, 15
        ldir
        ld a, (pg)
        ld (cmdbuf + 7), a
        xor 1
        ld (pg), a
        call bank0
        jp issue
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
regs:   db 1, 0x00, 0, 0x0E, 2, 0x1F, 7, 0x00, 8, 0x0A, 9, 0x80, 15, 0, 18, 0, 23, 0, 25, 0, 26, 0, 27, 0, 28, 0, 29, 0, 30, 0, 45, 0, 0xFF
window: dw 0, 0, 255, 1023, 256, 0
copybg: dw 0, 512, 0, 0, 256, 212
        db 0, 0, 0xD0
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
        db "LUTADOR: V9968 not found.", 0
msg_vram:
        db "LUTADOR: it needs a V9968 with 4 MB.", 0
bank0_end:
        ds 0x8000 - bank0_end, 0xFF
