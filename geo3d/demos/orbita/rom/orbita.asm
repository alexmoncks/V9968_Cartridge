; SPDX-License-Identifier: MIT
; Copyright (c) 2026 Alex Moncks
; ============================================================================
; orbita.asm - plays the Orbita demo on geo3d v2.0 + V9968 (4 MB ASCII16 ROM)
;
; The demo is a fixed film: src/export.js turns every picture into a list of
; operations (matrices, positions, 2D copies, palette) and this program sends
; them. geo3d does the 3D. Nothing here knows about rockets.
;
; Every picture: its operations, OP_END (wait until all is drawn and for the
; next vertical blank due, then show the page), then the
; palette that goes with it.
;
; Rules kept: no write to R#32-R#58 or to geo3d's registers while a RUN is
; busy; while waiting for a RUN or for the blank the Z80 sends the textures of the second half
; to VRAM through port 98h, 64 bytes at a time (bg_*). No interrupts: R#15
; stays 2 (CE) and the vertical blank is read in PORT#4 bit 0, which leaves
; R#15 alone.
;
; VRAM, 16 banks of 256 KB: 0 pages 0-1 and the text sheet (row 512), 1-3
; rocket, pad, smoke, 4 the picture before a cut, 5-10 the Earth, 11-13
; station, capsule, smoke with the palette of space.
; Assemble: build.py (z80asm 1.8)
; ============================================================================
        include "out/ports.asm"
        include "out/equ.asm"

VDP_DATA:   equ PORT_BASE
VDP_CTRL:   equ PORT_BASE + 1
VDP_PAL:    equ PORT_BASE + 2
VDP_IND:    equ PORT_BASE + 3
VDP_PORT4:  equ PORT_BASE + 4
GEO_IDX:    equ PORT_BASE + 5
GEO_DAT:    equ PORT_BASE + 7
ENASLT:     equ 0x0024
INITXT:     equ 0x006C
CHPUT:      equ 0x00A2
RSLREG:     equ 0x0138
EXPTBL:     equ 0xFCC1
BANK2_SEL:  equ 0x7000

; RAM (the test script reads the first ones)
frame:      equ 0xC000              ; 2: pictures shown since the start of the film
vtotal:     equ 0xC002              ; 2: vertical blanks since then
late:       equ 0xC004              ; 2: pictures that took more than 2 blanks
bg_left:    equ 0xC006              ; 1: background loads still to do
loops:      equ 0xC007              ; 1: times the film has ended
vcount:     equ 0xC008              ; 1: blanks since the last flip
page:       equ 0xC009              ; 1: page being drawn, 0 or 1
curbank:    equ 0xC00A              ; 1: ROM bank of the film
srcbank:    equ 0xC00B              ; 1: R#30
objtab:     equ 0xC00C              ; 2: object table of this part
bg_ptr:     equ 0xC00E              ; 2: ROM address of the next 256 bytes
bg_cnt:     equ 0xC010              ; 1: blocks of 256 left in this load
bg_bank:    equ 0xC011              ; 1: its ROM bank
bg_next:    equ 0xC012              ; 2: next entry of the load list
stride:     equ 0xC014              ; 1: TSTRIDE in geo3d
lop:        equ 0xC015              ; 1: LOP in geo3d
pace:       equ 0xC016              ; 1: vertical blanks a picture
bg_q:       equ 0xC017              ; 1: quarters of the block left
ram_end:    equ 0xC018

        org 0x4000
        db "AB"
        dw init
        dw 0, 0, 0
        ds 6, 0
        db "ROM_AS16"
        include "../../../tools/mapper_tag_ascii16.asm"

init:   di
        ld sp, 0xF000
        ld hl, 0xC000
        ld de, 0xC001
        ld bc, ram_end - 0xC000
        ld (hl), 0
        ldir
        call RSLREG                     ; page 2 -> this cartridge's slot
        rrca
        rrca
        and 3
        ld c, a
        ld b, 0
        ld hl, EXPTBL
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
        ld h, 0x80
        call ENASLT
        di
        call vdp_init
        ld a, 0x49                      ; geo3d's version
        out (GEO_IDX), a
        in a, (GEO_DAT)
        cp 0x20
        ld hl, msg_geo
        jp nz, stop
        call vram_test
        ld hl, msg_vram
        jp nz, stop
        call geo_init
        ; the text sheet first, "wait" on the screen, then the first half
        ld hl, load_boot
        ld b, LOAD_FIRST
        call load_list
        call wait_ce
        ld hl, cmd_wait
        ld a, 32
        ld b, 15
        call issue
        ld a, 7
        ld b, 16
        call wreg
        ld a, 31
        out (VDP_PAL), a
        out (VDP_PAL), a
        out (VDP_PAL), a
        ld a, 0x40
        ld b, 1
        call wreg                       ; display on, no interrupts
        ld b, LOAD_BOOT - LOAD_FIRST
        ld hl, load_boot + LOAD_FIRST * 7
        call load_list
        ; the second half goes in the background
        ld a, LOAD_BG
        ld (bg_left), a
        ld hl, load_bg
        ld (bg_next), hl

film:   ld a, 1
        ld (page), a
        ld hl, 0
        ld (frame), hl
        ld (vtotal), hl
        ld (late), hl
        call set_ypage
        ld a, FILM_BANK
        ld (curbank), a
        ld (BANK2_SEL), a
        ld hl, 0x8000

; ---------------------------------------------------------------- the player
next:   ld a, (hl)
        inc hl
        add a, a
        ld e, a
        ld d, 0
        ex de, hl
        ld bc, ops
        add hl, bc
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a
        ex de, hl
        push de
        ret

ops:    dw op_end, op_mat, op_light, op_focal, op_run, op_sky, op_pal, op_spr
        dw op_blit, op_stars, op_rect, op_save, op_raw, op_model, op_bank, op_over
        dw op_pace

; a new ROM bank
op_bank:
        ld a, (curbank)
        inc a
        ld (curbank), a
        ld (BANK2_SEL), a
        ld hl, 0x8000
        jr next

op_pace:                                ; vertical blanks a picture
        ld a, (hl)
        inc hl
        ld (pace), a
        jp next

op_over:
        ld hl, loops
        inc (hl)
        jr film

; matrix, 18 bytes / light, 6 / focal length, 2
op_mat: call wait_geo
        xor a
        ld b, 18
        jr geo_out
op_light:
        call wait_geo
        ld a, 0x5A
        ld b, 6
        jr geo_out
op_focal:
        call wait_geo
        ld a, 0x18
        ld b, 2
geo_out:
        out (GEO_IDX), a
        ld c, GEO_DAT
        otir
        jp next

; object, TX, TY, TZ: one RUN
op_run: call wait_geo
        ld a, (hl)
        inc hl
        ld e, a
        ld a, 0x12
        out (GEO_IDX), a
        ld c, GEO_DAT
        outi
        outi
        outi
        outi
        outi
        outi
        push hl
        ld a, e                         ; 11 bytes an object
        add a, a
        ld l, a
        ld h, 0
        ld d, h
        ld a, e
        ld e, l                         ; DE = 2 n
        add hl, hl
        add hl, hl                      ; 8 n
        add hl, de                      ; 10 n
        ld e, a
        add hl, de                      ; 11 n
        ld de, (objtab)
        add hl, de
        ld a, 0x54
        out (GEO_IDX), a                ; VFIRST, FFIRST
        outi
        outi
        outi
        outi
        ld a, 0x42
        out (GEO_IDX), a                ; NVERT
        outi
        ld a, 0x59
        out (GEO_IDX), a                ; NFACE
        outi
        ld a, 0x6A
        out (GEO_IDX), a
        outi
        ld a, 0x6D
        out (GEO_IDX), a
        outi
        ld a, (stride)
        cp (hl)
        jr z, or_1
        ld a, 0x64
        out (GEO_IDX), a
        ld a, (hl)
        ld (stride), a
        out (GEO_DAT), a
or_1:   inc hl
        ld a, (hl)
        inc hl
        or a
        call nz, set_src
        ld a, (lop)
        cp (hl)
        jr z, or_2
        ld a, 0x45
        out (GEO_IDX), a
        ld a, (hl)
        ld (lop), a
        out (GEO_DAT), a
or_2:   ld a, 0x48
        out (GEO_IDX), a
        ld a, 7                         ; RUN, faces, textures
        out (GEO_DAT), a
        pop hl
        jp next

; bands: rows, colour
op_sky: call idle
        ld b, (hl)
        inc hl
        push bc
        ld a, 36
        call vreg17
        xor a
        out (VDP_IND), a                ; DX = 0
        out (VDP_IND), a
        out (VDP_IND), a                ; DY = 0 of the page
        ld a, (page)
        out (VDP_IND), a
        xor a
        out (VDP_IND), a                ; NX = 256
        inc a
        out (VDP_IND), a
        pop bc
os_1:   call ce
        ld a, 42
        call vreg17                     ; NY, colour; DY goes on by itself
        ld c, VDP_IND
        inc b
        outi
        xor a
        out (VDP_IND), a
        inc b
        outi
        xor a
        out (VDP_IND), a
        ld a, 0xC0
        out (VDP_IND), a
        djnz os_1
        jp next

; X, Y, colour
op_stars:
        call idle
        ld b, (hl)
        inc hl
ot_1:   call ce
        ld a, 36
        call vreg17
        ld c, VDP_IND
        inc b
        outi
        xor a
        out (VDP_IND), a
        inc b
        outi
        ld a, (page)
        out (VDP_IND), a
        ld a, 44
        call vreg17
        inc b
        outi
        xor a
        out (VDP_IND), a
        ld a, 0x50
        out (VDP_IND), a
        djnz ot_1
        jp next

; bank, SX, SY, DX, DY, NX, NY, step (2): a scaled picture, LRMM + TIMP
op_spr: call idle
        ld a, (hl)
        inc hl
        call set_src
        ld a, 32
        call vreg17
        ld c, VDP_IND
        call out_xy4
        ld a, (hl)                      ; NX (1-120)
        inc hl
        out (VDP_IND), a
        xor a
        out (VDP_IND), a
        call out_tail
        ld a, 47
        call vreg17
        outi
        outi
        xor a
        out (VDP_IND), a
        out (VDP_IND), a
        ld a, 0x38
        jp go46

; SX, SY (2), DX, DY, NX, NY: from the text sheet, LMMM + TIMP
op_blit:
        call idle
        xor a
        call set_src
        ld a, 32
        call vreg17
        ld c, VDP_IND
        outi
        xor a
        out (VDP_IND), a
        outi
        outi
        call out_dxy
        ld a, (hl)
        inc hl
        call out_nx
        call out_tail
        ld a, 0x98
go46:   ld b, 46
        call wreg
        jp next

; SX, SY, NX, NY, DX, DY: from the picture before the cut, HMMM
op_rect:
        call idle
        ld a, 4
        call set_src
        ld a, 40                        ; NX and NY come first
        call vreg17
        ld c, VDP_IND
        ld d, h
        ld e, l
        inc hl
        inc hl
        ld a, (hl)
        inc hl
        call out_nx
        call out_tail
        ex de, hl                       ; DE = DX, DY
        ld a, 32
        call vreg17
        outi
        xor a
        out (VDP_IND), a
        outi
        xor a
        out (VDP_IND), a
        ex de, hl
        call out_dxy
        ld a, 0xD0
        jp go46

; keep the picture on show (the other page) in bank 4
op_save:
        call idle
        push hl
        ld a, 0x40
        call set_src
        ld a, 32
        call vreg17
        xor a
        out (VDP_IND), a
        out (VDP_IND), a
        out (VDP_IND), a
        ld a, (page)
        xor 1
        out (VDP_IND), a
        ld hl, save_tail
        ld bc, 11 * 256 + VDP_IND
        otir
        call ce
        xor a
        call set_src
        pop hl
        jp next
save_tail:
        db 0, 0, 0, 0, 0, 1, 212, 0, 0, 0, 0xD0

; the picture before the cut turned and scaled: SX, SY, DX (2 each), DY (1),
; NX, NY, VX, VY (2 each)
op_raw: call idle
        ld a, 4
        call set_src
        ld a, 32
        call vreg17
        ld c, VDP_IND
        ld b, 7
        otir
        ld a, (page)
        out (VDP_IND), a
        ld b, 4
        otir
        xor a
        out (VDP_IND), a
        out (VDP_IND), a
        ld a, 47
        call vreg17
        ld b, 4
        otir
        ld a, 0x38
        jp go46

; all drawn: show it
op_end: call idle
        push hl
        ; vcount holds the blanks not used yet: a late picture is made up for
        ; by the next ones, so the film keeps its length
        ld a, (pace)
        ld c, a
        ld a, (vcount)
        cp c
        jr c, oe_1
        jr z, oe_1
        ld hl, (late)
        inc hl
        ld (late), hl
oe_1:   ld a, (vcount)
        ld b, a
oe_2:   call bg_step                    ; the spare time of a picture
        call vpoll                      ; always right after a blank
        ld a, (vcount)
        cp b
        jr z, oe_2
        cp c
        jr c, oe_1
        sub c
        cp 8
        jr c, oe_3
        xor a                           ; hopelessly late (a load): start again
oe_3:   ld (vcount), a
        ld a, (page)
        ld b, a
        rrca
        rrca
        rrca
        or 0x1F                         ; page 0: 1Fh, page 1: 3Fh
        ld c, a
        ld a, b
        xor 1
        ld (page), a
        ld a, c
        ld b, 2
        call wreg
        ld hl, (frame)
        inc hl
        ld (frame), hl
        call set_ypage
        pop hl
        jp next

; first colour, count, 3 bytes a colour
op_pal: ld a, (hl)
        inc hl
        ld b, 16
        call wreg
        ld b, (hl)
        inc hl
        ld c, VDP_PAL
        ld d, 3
op_1:   ld a, b
        ld b, 0xFF
        outi
        outi
        outi
        ld b, a
        djnz op_1
        jp next

; a part's models: number
op_model:
        call wait_geo
        ld a, (hl)
        inc hl
        push hl
        or a
        jr z, om_1
om_bg:  push af                         ; the second half needs its textures
        call bg_step
        call vpoll
        pop af
        ld hl, bg_left
        inc (hl)
        dec (hl)
        jr nz, om_bg
om_1:   ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        ld de, parts
        add hl, de
        ld e, (hl)
        inc hl
        ld d, (hl)
        inc hl
        ld (objtab), de
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a                         ; HL = the part's pieces
om_2:   ld a, (hl)                      ; ROM bank, 0: the end
        or a
        jr z, om_4
        ld (BANK2_SEL), a
        inc hl
        ld e, (hl)
        inc hl
        ld d, (hl)
        inc hl
        push de                         ; address
        ld e, (hl)
        inc hl
        ld d, (hl)
        inc hl
        push de                         ; bytes
        ld a, (hl)                      ; pointer register (low), its value
        inc hl
        out (GEO_IDX), a
        ld a, (hl)
        inc hl
        out (GEO_DAT), a
        ld a, (hl)                      ; and the high one
        inc hl
        out (GEO_IDX), a
        ld a, (hl)
        inc hl
        out (GEO_DAT), a
        ld a, (hl)                      ; stream
        inc hl
        out (GEO_IDX), a
        pop de
        ex (sp), hl
        ld c, GEO_DAT
        ld b, e
        ld a, e
        or a
        jr z, om_3
        inc d
om_3:   otir
        push de
        call vpoll
        pop de
        dec d
        jr nz, om_3
        pop hl
        jr om_2
om_4:   ld a, (curbank)
        ld (BANK2_SEL), a
        pop hl
        jp next

; ---------------------------------------------------------------- small parts
out_xy4:                                ; SX, SY, then DX, DY of the page
        outi
        xor a
        out (VDP_IND), a
        outi
        xor a
        out (VDP_IND), a
out_dxy:
        outi
        xor a
        out (VDP_IND), a
        outi
        ld a, (page)
        out (VDP_IND), a
        ret
out_nx: out (VDP_IND), a                ; NX, 0 = 256
        cp 1
        ld a, 0
        rla
        out (VDP_IND), a
        ret
out_tail:                               ; NY, CLR = 0, ARG = 0
        outi
        xor a
        out (VDP_IND), a
        out (VDP_IND), a
        out (VDP_IND), a
        ret

wreg:   out (VDP_CTRL), a               ; A = value, B = register
        ld a, b
        or 0x80
        out (VDP_CTRL), a
        ret
vreg17: out (VDP_CTRL), a               ; port 9Bh writes from register A on
        ld a, 0x80 + 17
        out (VDP_CTRL), a
        ret
set_src:                                ; R#30 = A if it is not
        push hl
        ld hl, srcbank
        cp (hl)
        ld (hl), a
        pop hl
        ret z
        push af                         ; the V9968 reads R#30 at every dot: the
        call ce                         ; copy under way must end first
        pop af
        out (VDP_CTRL), a
        ld a, 0x80 + 30
        out (VDP_CTRL), a
        ret
set_ypage:
        ld a, 0x46
        out (GEO_IDX), a
        xor a
        out (GEO_DAT), a
        ld a, (page)
        out (GEO_DAT), a
        ret
issue:  call vreg17                     ; HL = B registers from A on
        ld c, VDP_IND
        otir
        ret

; geo3d and the command engine idle
idle:   call wait_geo
wait_ce:
ce:     in a, (VDP_CTRL)                ; S#2 (R#15 = 2)
        rrca
        ret nc
        call vpoll
        jr ce

vpoll:  in a, (VDP_PORT4)               ; bit 0: a vertical blank
        rrca
        ret nc
        ld a, 1
        out (VDP_PORT4), a              ; clear it; bit 7 = 0 keeps R#20.. unlocked
        push hl
        ld hl, vcount
        inc (hl)
        ld hl, (vtotal)
        inc hl
        ld (vtotal), hl
        pop hl
        ret

wait_geo:
        in a, (GEO_IDX)
        rrca
        ret nc
        call vpoll
        ld a, (bg_left)
        or a
        call nz, bg_step
        jr wait_geo

; 64 bytes of the background loads. Keeps HL, DE, BC.
bg_step:
        ld a, (bg_left)
        or a
        ret z
        push hl
        push bc
        push de
        ld a, (bg_cnt)
        or a
        jr nz, bg_1
        ld hl, (bg_next)
        call load_addr                  ; HL = ROM address, A = bank, D = blocks
        ld (bg_bank), a
        ld (bg_ptr), hl
        ld a, d
        ld (bg_cnt), a
        ld a, 4
        ld (bg_q), a
bg_1:   ld a, (bg_bank)
        ld (BANK2_SEL), a
        ld hl, (bg_ptr)
        ld c, VDP_DATA
        ld a, 2
        call o2_1                       ; 64 bytes
        ld (bg_ptr), hl
        ld a, (curbank)
        ld (BANK2_SEL), a
        ld hl, bg_q
        dec (hl)
        jr nz, bg_2
        ld (hl), 4
        ld hl, bg_cnt
        dec (hl)
        jr nz, bg_2
        ld hl, (bg_next)
        ld de, 7
        add hl, de
        ld (bg_next), hl
        ld hl, bg_left
        dec (hl)
bg_2:   pop de
        pop bc
        pop hl
        ret

; HL = an entry: VRAM bank, R#14, address high, ROM bank, address (2), blocks.
; Sets the VRAM address. Returns A = ROM bank, HL = address, D = blocks
load_addr:
        ld a, (hl)
        inc hl
        ld b, 28
        call wreg
        ld a, (hl)
        inc hl
        ld b, 14
        call wreg
        xor a
        out (VDP_CTRL), a
        ld a, (hl)
        inc hl
        or 0x40
        out (VDP_CTRL), a
        ld a, (hl)
        inc hl
        ld c, (hl)
        inc hl
        ld b, (hl)
        inc hl
        ld d, (hl)
        ld h, b
        ld l, c
        ret

load_list:                              ; HL = entries, B = how many
        push bc
        push hl
        call load_addr
        ld (BANK2_SEL), a
ll_1:   push de
        call out256
        pop de
        dec d
        jr nz, ll_1
        pop hl
        ld de, 7
        add hl, de
        pop bc
        djnz load_list
        ret

out256: ld c, VDP_DATA                  ; 18 T a byte
        ld a, 8
o2_1:   REPT_OUTI
        dec a
        jp nz, o2_1
        ret

; ---------------------------------------------------------------- set-up
vdp_init:
        xor a
        out (VDP_PORT4), a              ; bit 7 = 0: unlock R#20, R#21, R#28-R#30
        ld hl, init_regs
vi_1:   ld a, (hl)
        cp 0xFF
        jr z, vi_2
        ld b, a
        inc hl
        ld a, (hl)
        inc hl
        call wreg
        jr vi_1
vi_2:   call ce
        ld hl, cmd_clear                ; bank 0 pages 0 and 1, then all of bank 4
        ld a, 36
        ld b, 11
        call issue
        call ce
        ld a, 0x40
        ld b, 30
        call wreg
        ld hl, cmd_clear4
        ld a, 36
        ld b, 11
        call issue
        call ce
        xor a
        ld b, 30
        call wreg
        xor a                           ; palette: all black
        ld b, 16
        call wreg
        ld b, 0
        xor a
vi_3:   out (VDP_PAL), a
        out (VDP_PAL), a
        out (VDP_PAL), a
        djnz vi_3
        ld a, 51                        ; the LRMM window: the whole bank
        call vreg17
        ld hl, window
        ld bc, 8 * 256 + VDP_IND
        otir
        ret
init_regs:
        db 46, 0                        ; STOP
        db 1, 0                         ; display off, no interrupts
        db 21, 0                        ; V9968 mode
        db 20, 0x11                     ; EPAL, high-speed commands
        db 0, 0x0E                      ; GRAPHIC7: SCREEN 8
        db 2, 0x1F
        db 7, 0
        db 8, 0x0A                      ; sprites off
        db 9, 0x80                      ; 212 lines, 60 Hz
        db 15, 2                        ; S#2 for good
        db 23, 0
        db 25, 0
        db 26, 0
        db 27, 0
        db 28, 0
        db 29, 0
        db 30, 0
        db 0xFF
cmd_clear:  db 0, 0, 0, 0, 0, 1, 0, 2, 0, 0, 0xC0
cmd_clear4: db 0, 0, 0, 0, 0, 1, 0, 4, 0, 0, 0xC0
window:     dw 0, 0, 255, 1023

; 16 banks? a mark in bank 15 must not show in bank 0
vram_test:
        ld a, 15
        call vt_addr
        ld a, 0xA5
        out (VDP_DATA), a
        xor a
        call vt_addr
        ld a, 0x3C
        out (VDP_DATA), a
        ld a, 15
        ld b, 28
        call wreg
        xor a
        ld b, 14
        call wreg
        xor a
        out (VDP_CTRL), a
        out (VDP_CTRL), a
        ex (sp), hl
        ex (sp), hl
        in a, (VDP_DATA)
        cp 0xA5
        push af
        xor a
        ld b, 28
        call wreg
        pop af
        ret
vt_addr:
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

geo_init:
        ld a, 0x6F
        out (GEO_IDX), a
        ld a, 1
        out (GEO_DAT), a                ; XCTRL: extended mode
        ld a, 0x18
        out (GEO_IDX), a
        ld hl, geo_18
        ld bc, 12 * 256 + GEO_DAT
        otir
        ld a, 0x44
        out (GEO_IDX), a
        xor a
        out (GEO_DAT), a                ; COLOR
        out (GEO_DAT), a                ; LOP = IMP
        ld a, 0x60
        out (GEO_IDX), a
        ld b, 5
gi_1:   xor a
        out (GEO_DAT), a                ; TEXX, TEXY, TSTRIDE
        djnz gi_1
        ret
geo_18: dw 256, 128, 106, 16, 256, 212  ; F CX CY ZNEAR W H

stop:   push hl                         ; a message on the text screen
        xor a
        ld b, 21
        call wreg
        ld a, 1
        ld b, 21
        call wreg
        xor a
        ld b, 15
        call wreg
        call INITXT
        di
        pop hl
st_1:   ld a, (hl)
        or a
        jr z, st_2
        push hl
        call CHPUT
        di
        pop hl
        inc hl
        jr st_1
st_2:   jr st_2
msg_geo:
        db "ORBITA: geo3d v2.0 not found.", 13, 10, 0
msg_vram:
        db "ORBITA: the V9968 needs 4 MB of VRAM.", 13, 10, 0

        include "out/tables.asm"
bank0_end:
        ds 0x8000 - bank0_end, 0xFF
