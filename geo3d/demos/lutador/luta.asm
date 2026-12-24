; SPDX-License-Identifier: MIT
; Copyright (c) 2026 Alex Moncks
; ============================================================================
; luta.asm - two fighters on an animated stage with parallax, SCREEN 8 on a
; V9968 with 4 MB (ASCII16 MegaROM made by luta.py; no geo3d needed)
;
; 30 pictures and 60 steps of the fight a second. Names that start with A_,
; as in CP A_X, are read as register A by z80asm: animations are AN_X.
; Every picture is drawn whole on the hidden page: the city (its smoke has
; several pictures), the sheds and trains over it (TIMP), the floor in strips
; that move faster the nearer they are, shadows, fighters, fireballs.
; VRAM: bank 0 lines 0 and 256 the pages, 512 names, 528 shadow; bank 1 the
; stage, each layer 512 dots wide in two halves; banks 2-15 the poses.
; The sheets face left: a fighter facing right is mirrored (LRMM + DIX).
; R#15 = 2 (S#2) while drawing, 0 (S#0) while waiting for the blank.
; ============================================================================
        include "out/inc/luta_equ.asm"
VDP_DATA:   equ PORT_BASE
VDP_CTRL:   equ PORT_BASE + 1
VDP_PAL:    equ PORT_BASE + 2
VDP_IND:    equ PORT_BASE + 3
VDP_PORT4:  equ PORT_BASE + 4
F_VOLTA:    equ 0
F_SEGURA:   equ 1
F_LIVRE:    equ 2
F_AR:       equ 3
; RAM
my_slot:    equ 0xC000
frame:      equ 0xC001          ; 2
late:       equ 0xC003          ; 2
pg:         equ 0xC005
paused:     equ 0xC006
stepreq:    equ 0xC007
hold:       equ 0xC008          ; keys down: 0 left 1 right 2 up 3 down 4 space 5 N 6 K 7 G
hit:        equ 0xC009          ; just pressed, same bits
hold2:      equ 0xC00A          ; 0 Z 1 X 2 A 3 S 4 C 5 V 6 B
hit2:       equ 0xC00B
cam:        equ 0xC00C          ; 0..CAM_MAX
farn:       equ 0xC00D          ; picture of the city, its clock
fart:       equ 0xC00E
aion:       equ 0xC00F
cmdbuf:     equ 0xC010          ; 15
aipos:      equ 0xC020
aitime:     equ 0xC021
bop:        equ 0xC022          ; band: command, offset
boff:       equ 0xC023
foe:        equ 0xC024          ; 2: the other fighter, while one is handled
shot:       equ 0xC026          ; 2: his fireball
vbls:       equ 0xC028          ; blanks since the last page flip
; objects, IX
O_X:        equ 0               ; 2: place on the stage
O_MIR:      equ 2               ; 1: faces right
O_ANIM:     equ 3
O_STEP:     equ 4
O_TIME:     equ 5
O_POSES:    equ 6               ; 2
O_ANIMS:    equ 8               ; 2
O_ON:       equ 10
O_DY:       equ 11              ; height of the base line from the floor
O_FX:       equ 12              ; 1: a fireball
OSIZE:      equ 16
f1:         equ 0xC040
f2:         equ 0xC050
s1:         equ 0xC060
s2:         equ 0xC070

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
        ld hl, objs
        ld de, f1
        ld bc, 4 * OSIZE
        ldir
        ld a, 1
        ld (pg), a
        ld (aion), a
        ld a, FARRATE
        ld (fart), a
        ld a, CAM_MAX / 2
        ld (cam), a
        ld ix, f1
        call load_time
        ld ix, f2
        call load_time
        in a, (VDP_CTRL)

main:   call vpoll
mn_w:   call vpoll1                     ; two blanks a picture: 30 a second
        ld a, (vbls)
        cp 2
        jr c, mn_w
        jr z, mn_x
        ld hl, (late)
        inc hl
        ld (late), hl
mn_x:   xor a
        ld (vbls), a
mn_v:   ld a, (pg)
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
        jr mn_3
mn_2:   ld a, (paused)
        or a
        jr nz, mn_4
        call logic                      ; the fight goes at 60 steps a second
        xor a
        ld (hit), a
        ld (hit2), a
        call vpoll
mn_3:   call logic
mn_4:   call stage
        call vpoll
        call s2sel
        ld ix, f2
        call shadow
        ld ix, f1
        call shadow
        ld ix, f2
        call draw
        ld ix, f1
        call draw
        ld ix, s1
        call draw
        ld ix, s2
        call draw
        call names
        jp main

; a blank since the last look? (they are 16.7 ms apart: looked at in time)
vpoll:  call wait_ce                    ; R#15 = 0
vpoll1: in a, (VDP_CTRL)
        rlca
        ret nc
        ld a, (vbls)
        inc a
        ld (vbls), a
        ret
wreg:   out (VDP_CTRL), a
        ld a, b
        or 0x80
        out (VDP_CTRL), a
        ret
s2sel:  ld a, 2
        out (VDP_CTRL), a
        ld a, 0x80 + 15
        out (VDP_CTRL), a
        ret
ce:     in a, (VDP_CTRL)                ; with R#15 = 2
        rrca
        jr c, ce
        ret
wait_ce:
        call s2sel
        call ce
        xor a
        ld b, 15
        jr wreg
issue:  call ce
        ld a, 32
        out (VDP_CTRL), a
        ld a, 0x80 + 17
        out (VDP_CTRL), a
        ld hl, cmdbuf
        ld bc, 15 * 256 + VDP_IND
        otir
        ret

; ---------------------------------------------------------------- the stage
stage:  call s2sel
        call ce
        ld a, 0x01                      ; from bank 1 to bank 0
        ld b, 30
        call wreg
        ld a, (cam)                     ; HL -> the offsets for this place
        ld l, a
        ld h, 0
        ld e, a
        ld d, h
        ld b, NBAND - 1
sg_m:   add hl, de
        djnz sg_m
        ld de, T_OFF
        add hl, de
        ld a, 0xD0                      ; HMMM
        ld (bop), a
        ld a, (hl)
        ld (boff), a
        push hl
        if YA > 0
        ld a, (farn)                    ; the city's moving part
        ld hl, 0
        or a
        jr z, sg_1
        ld b, a
        ld de, 2 * YA
sg_0:   add hl, de
        djnz sg_0
sg_1:   ex de, hl
        ld bc, 0 * 256 + YA
        call band
        endif
        ld de, S_FARS
        ld bc, YA * 256 + YH - YA
        call band
        pop hl
        inc hl
        ld a, (hl)
        ld (boff), a
        push hl
        ld de, S_MIDO
        ld bc, YH * 256 + YC - YH
        call band
        ld a, 0x98                      ; LMMM, TIMP: roofs over the city
        ld (bop), a
        ld de, S_MIDT
        ld bc, MTOP * 256 + YH - MTOP
        call band
        ld a, 0xD0
        ld (bop), a
        pop hl
        ; the floor: strips side by side in both halves (the second half is
        ; 212 - YC lines further down)
        ld iy, S_FLOOR
        ld b, YC
sg_f:   inc hl
        ld a, (hl)
        ld (boff), a
        ld a, 212
        sub b
        cp STRIP
        jr c, sg_l
        ld a, STRIP
sg_l:   ld c, a
        push hl
        push bc
        push iy
        pop de
        ld hl, 212 - YC
        call band2
        pop bc
        pop hl
        ld e, c
        ld d, 0
        add iy, de
        ld a, b
        add a, c
        ld b, a
        cp 212
        jr c, sg_f
        ret

; a band of the stage: DE = its line in bank 1, B = line on the screen, C =
; height; (boff) = the first column shown. The second half: HL lines below.
band:   ld l, c
        ld h, 0
band2:  push hl
        call ce
        ld a, 32
        out (VDP_CTRL), a
        ld a, 0x80 + 17
        out (VDP_CTRL), a
        ld a, (boff)
        out (VDP_IND), a                ; SX
        ld l, a
        xor a
        out (VDP_IND), a
        ld a, e
        out (VDP_IND), a                ; SY
        ld a, d
        out (VDP_IND), a
        xor a
        out (VDP_IND), a                ; DX = 0
        out (VDP_IND), a
        ld a, b
        out (VDP_IND), a                ; DY
        ld a, (pg)
        out (VDP_IND), a
        ld h, 0
        xor a
        sub l
        jr nz, bd_1
        inc h                           ; offset 0: all 256 columns
bd_1:   out (VDP_IND), a                ; NX = 256 - offset
        ld a, h
        out (VDP_IND), a
        ld a, c
        out (VDP_IND), a                ; NY
        xor a
        out (VDP_IND), a
        out (VDP_IND), a
        out (VDP_IND), a
        ld a, (bop)
        out (VDP_IND), a
        ld a, l
        pop hl
        or a
        ret z
        add hl, de
        ex de, hl
        ld l, a
        call ce
        ld a, 32
        out (VDP_CTRL), a
        ld a, 0x80 + 17
        out (VDP_CTRL), a
        xor a
        out (VDP_IND), a                ; SX = 0
        out (VDP_IND), a
        ld a, e
        out (VDP_IND), a
        ld a, d
        out (VDP_IND), a
        xor a
        sub l
        out (VDP_IND), a                ; DX = 256 - offset
        ld a, 0
        out (VDP_IND), a
        ld a, b
        out (VDP_IND), a
        ld a, (pg)
        out (VDP_IND), a
        ld a, l
        out (VDP_IND), a                ; NX = offset
        xor a
        out (VDP_IND), a
        ld a, c
        out (VDP_IND), a
        xor a
        out (VDP_IND), a
        out (VDP_IND), a
        out (VDP_IND), a
        ld a, (bop)
        out (VDP_IND), a
        ret

names:  ld hl, nm_1
        call nm_go
        ld hl, nm_2
nm_go:  ld de, cmdbuf
        ld bc, 15
        ldir
        ld a, (pg)
        ld (cmdbuf + 7), a
        call ce
        xor a
        ld b, 30
        call wreg
        jp issue
nm_1:   dw 0, 512, 8, 4, 32, 12
        db 0, 0, 0xD0
nm_2:   dw 32, 512, 216, 4, 32, 12
        db 0, 0, 0xD0

; HL = the fighter's column on the screen
scr_x:  ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        ld a, (cam)
        ld e, a
        ld d, 0
        or a
        sbc hl, de
        ret
shadow: call scr_x
        ld de, 28
        or a
        sbc hl, de
        ld bc, 0 * 256 + 56             ; B = cut at the left, C = width
        bit 7, h
        jr z, sh_1
        ld a, l
        neg
        cp 56
        ret nc
        ld b, a
        ld a, 56
        sub b
        ld c, a
        ld hl, 0
sh_1:   ld a, h
        or a
        ret nz
        ld a, l
        add a, c
        jr nc, sh_2
        ld e, a
        ld a, c
        sub e
        ld c, a
sh_2:   ld a, b
        ld (cmdbuf + 0), a
        ld a, l
        ld (cmdbuf + 4), a
        ld a, c
        or a
        ret z
        ld (cmdbuf + 8), a
        ld hl, 528
        ld (cmdbuf + 2), hl
        ld a, FEET - 5
        ld (cmdbuf + 6), a
        ld a, (pg)
        ld (cmdbuf + 7), a
        xor a
        ld (cmdbuf + 1), a
        ld (cmdbuf + 5), a
        ld (cmdbuf + 9), a
        ld (cmdbuf + 11), a
        ld (cmdbuf + 12), a
        ld (cmdbuf + 13), a
        ld a, 8
        ld (cmdbuf + 10), a
        ld a, 0x98
        ld (cmdbuf + 14), a
        call ce
        xor a
        ld b, 30
        call wreg
        jp issue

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
        dec a
        jp z, fire
        ld b, 50                        ; a hit: reach, answer
        ld c, AN_DANO
        dec a
        jr z, st_hit
        ld b, 58
        ld c, AN_QUEDA
st_hit: push ix
        ld ix, (foe)
        call can_hit
        jr nz, st_no
        push bc
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        pop bc
        ex (sp), ix
        ld e, (ix + O_X)
        ld d, (ix + O_X + 1)
        ex (sp), ix
        or a
        sbc hl, de
        bit 7, h
        jr z, st_p
        ex de, hl
        ld hl, 0
        or a
        sbc hl, de
st_p:   ld a, h
        or a
        jr nz, st_no
        ld a, l
        cp b
        jr nc, st_no
        ld a, c
        call start0
st_no:  pop ix
        ret
start0: ld (ix + O_ANIM), a             ; without events
        ld (ix + O_STEP), 0
        call step_ptr
        inc hl
        inc hl
        inc hl
        ld a, (hl)
        ld (ix + O_TIME), a
        ret
can_hit:                                ; Z: the fighter IX can be hit
        push bc
        call flags
        pop bc
        and 8
        ret nz
        ld a, (ix + O_ANIM)
        cp AN_DANO
        jr z, ch_n
        xor a
        ret
ch_n:   or 1
        ret
fire:   ld iy, (shot)                   ; the fighter's fireball, if it is free
        ld a, (iy + O_ON)
        or a
        ret nz
        ld (iy + O_ON), 1
        ld a, (ix + O_MIR)
        ld (iy + O_MIR), a
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        ld de, 34
        or a
        jr nz, fi_1
        ld de, 0 - 34
fi_1:   add hl, de
        ld (iy + O_X), l
        ld (iy + O_X + 1), h
        push ix
        push iy
        pop ix
        xor a
        call start0
        pop ix
        ret

; one blank of the object IX
advance:
        call anim_ptr                   ; it moves vx forward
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
av_0:   ld e, a
        rlca
        sbc a, a
        ld d, a
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        add hl, de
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
        ld a, (ix + O_FX)
        or a
        jr nz, av_x
        ld a, AN_PARADO
        jp start
av_x:   ld (ix + O_ON), 0
        ret
av_h:   ld (ix + O_TIME), 1
        ret
av_l:   xor a
av_s:   ld (ix + O_STEP), a
        jp load_time

; ---------------------------------------------------------------- the fight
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
lg_1:   ld hl, f2
        ld (foe), hl
        ld hl, s1
        ld (shot), hl
        ld ix, f1
        ld iy, f2
        call face
        call player
        call advance
        call inside
        ld hl, f1
        ld (foe), hl
        ld hl, s2
        ld (shot), hl
        ld ix, f2
        ld iy, f1
        call face
        call robot
        call advance
        call inside
        ; the camera: half way between them, three dots a blank at most
        ld hl, (f1 + O_X)
        ld de, (f2 + O_X)
        add hl, de
        srl h
        rr l
        ld de, 128
        or a
        sbc hl, de
        jr nc, lg_2
        ld hl, 0
lg_2:   ld de, CAM_MAX
        push hl
        or a
        sbc hl, de
        pop hl
        jr c, lg_3
        ex de, hl
lg_3:   ld a, (cam)
        ld b, a
        ld a, l
        sub b                           ; where to - where
        jr z, lg_6
        jr c, lg_4
        cp 3
        jr c, lg_5
        ld a, 3
        jr lg_5
lg_4:   cp 0 - 3
        jr nc, lg_5
        ld a, 0 - 3
lg_5:   add a, b
        ld (cam), a
lg_6:   ; fireballs
        ld ix, s1
        ld iy, f2
        call ball
        ld ix, s2
        ld iy, f1
        call ball
        ; two of them meet
        ld a, (s1 + O_ON)
        ld b, a
        ld a, (s2 + O_ON)
        and b
        ret z
        ld a, (s1 + O_ANIM)
        ld b, a
        ld a, (s2 + O_ANIM)
        or b
        ret nz
        ld hl, (s1 + O_X)
        ld de, (s2 + O_X)
        call dist
        cp 24
        ret nc
        ld ix, s1
        ld a, 1
        call start0
        ld ix, s2
        ld a, 1
        jp start0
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

ball:   ld a, (ix + O_ON)
        or a
        ret z
        call advance
        ld a, (ix + O_ANIM)
        or a
        ret nz                          ; already bursting
        call scr_x                      ; out of the screen: gone
        ld de, 40
        add hl, de
        ld de, 336
        or a
        sbc hl, de
        jr c, bl_1
        ld (ix + O_ON), 0
        ret
bl_1:   ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        ld e, (iy + O_X)
        ld d, (iy + O_X + 1)
        call dist
        cp 22
        ret nc
        push ix
        push iy
        pop ix
        call can_hit
        jr nz, bl_2
        ld a, AN_DANO
        call start0
        pop ix
        ld a, 1
        jp start0
bl_2:   pop ix
        ret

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

inside: ; on the stage and on the screen
        ld a, (cam)
        ld l, a
        ld h, 0
        ld de, 18
        add hl, de
        ex de, hl                       ; DE = the first column allowed
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        push hl
        or a
        sbc hl, de
        pop hl
        bit 7, h
        jr nz, in_1
        jr c, in_1
        ld hl, 256 - 36
        add hl, de                      ; and the last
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

player: call flags
        bit F_LIVRE, a
        jr nz, pl_1
        ld a, (ix + O_ANIM)
        cp AN_ABAIXAR
        ret nz
        ld a, (hit2)                    ; crouching: low blows
        bit 0, a
        ld b, AN_SOCO_BAIXO
        jr nz, pl_go
        bit 1, a
        ld b, AN_RASTEIRA
        jr nz, pl_go
        ld a, (hold)
        bit 3, a
        ret nz
        ld a, AN_LEVANTAR
        jp start
pl_1:   ld a, (hit2)
        ld hl, blows
        ld c, 7
pl_2:   rrca
        ld b, (hl)
        jr c, pl_go
        inc hl
        dec c
        jr nz, pl_2
        ld a, (hit)
        bit 7, a
        ld b, AN_VITORIA
        jr nz, pl_go
        ld a, (hold)
        ld c, a
        bit 2, c
        jr z, pl_3
        ld b, AN_PULO                    ; up: forward too makes the somersault
        ld a, (ix + O_MIR)
        inc a                           ; 1: left, 2: right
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
pl_l:   ld a, (ix + O_ANIM)             ; the endless ones: only when changing
        cp b
        ret z
pl_go:  ld a, b
        jp start
blows:  db AN_SOCO, AN_CHUTE, AN_SOCO_FORTE, AN_CHUTE_FORTE, AN_HADOUKEN, AN_SHORYUKEN, AN_TATSUMAKI

; Ken by himself: a list of (animation, blanks); K stops him
robot:  ld a, (hit)
        bit 6, a
        jr z, rb_1
        ld a, (aion)
        xor 1
        ld (aion), a
rb_1:   call flags
        bit F_LIVRE, a
        ret z
        ld a, (aion)
        or a
        ld b, AN_PARADO
        jr z, pl_l
        ld hl, aitime
        ld a, (hl)
        or a
        jr z, rb_2
        dec (hl)
        ld a, (ix + O_ANIM)
        ret
rb_2:   ld a, (aipos)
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
        jr pl_l
plan:   db AN_PARADO, 40, AN_HADOUKEN, 0, AN_PARADO, 30, AN_FRENTE, 45, AN_SOCO, 0, AN_PARADO, 12, AN_CHUTE_FORTE, 0
        db AN_PARADO, 20, AN_SHORYUKEN, 0, AN_PARADO, 25, AN_TRAS, 60, AN_HADOUKEN, 0, AN_PARADO, 20, AN_MORTAL, 0
        db AN_PARADO, 15, AN_RASTEIRA, 0, AN_PARADO, 20, AN_TATSUMAKI, 0, AN_PARADO, 30, AN_TRAS, 50, AN_SOCO_FORTE, 0
        db AN_PARADO, 15, AN_PULO, 0, AN_PARADO, 20, AN_CHUTE, 0, 0xFF

; ---------------------------------------------------------------- a pose
draw:   ld a, (ix + O_ON)
        or a
        ret z
        call step_ptr
        ld a, (hl)
        inc hl
        ld c, (hl)                      ; C = dx, B = dy
        inc hl
        ld b, (hl)
        ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
        ld e, (ix + O_POSES)
        ld d, (ix + O_POSES + 1)
        add hl, de
        push hl
        pop iy                          ; IY -> bank, sx, sy (word), w, h, ax, ay
        bit 0, (ix + O_MIR)
        jr nz, dr_f
        ld a, c                         ; forward is to the left
        neg
        ld c, a
dr_f:   ld a, c
        ld (boff), a
        ld a, b
        add a, (ix + O_DY)
        ld l, a
        rlca
        sbc a, a
        ld h, a
        ld de, FEET
        add hl, de
        ld e, (iy + 7)
        ld d, 0
        or a
        sbc hl, de                      ; HL = the first line
        ld b, (iy + 5)
        ld e, (iy + 2)
        ld d, (iy + 3)
        bit 7, h
        jr z, dr_1
        ld a, l
        neg
        cp b
        ret nc
        ld c, a
        add a, e
        ld e, a
        jr nc, dr_0
        inc d
dr_0:   ld a, b
        sub c
        ld b, a
        ld l, 0
dr_1:   ld (cmdbuf + 2), de
        ld a, l
        cp 212
        ret nc
        ld (cmdbuf + 6), a
        add a, b
        jr c, dr_2
        cp 213
        jr c, dr_3
dr_2:   ld a, 212
        sub l
        ld b, a
dr_3:   ld a, b
        ld (cmdbuf + 10), a             ; NY
        call scr_x
        ld a, (boff)
        ld e, a
        rlca
        sbc a, a
        ld d, a
        add hl, de
        ld a, (iy + 6)
        bit 0, (ix + O_MIR)
        jr z, dr_5
        ld a, (iy + 4)
        dec a
        sub (iy + 6)
        ld e, a
        rlca
        sbc a, a
        ld d, a
        jr dr_6
dr_5:   ld e, a
        ld d, 0
dr_6:   or a
        sbc hl, de                      ; HL = the first column
        ld c, (iy + 4)
        ld b, 0
        bit 7, h
        jr z, dr_7
        inc h
        ret nz
        ld a, l
        neg
        ret z
        cp c
        ret nc
        ld b, a
        ld a, c
        sub b
        ld c, a
        ld hl, 0
dr_7:   ld a, h
        or a
        ret nz
        ld e, 0
        ld a, l
        add a, c
        jr nc, dr_8
        jr z, dr_8
        ld e, a
        ld a, c
        sub e
        ld c, a
dr_8:   ld d, l                         ; D = column, B / E = cut left / right, C = width
        ld a, c
        ld (cmdbuf + 8), a
        bit 0, (ix + O_MIR)
        jr nz, dr_9
        ld a, d
        ld (cmdbuf + 4), a
        ld a, (iy + 1)
        add a, b
        ld (cmdbuf + 0), a
        xor a
        jr dr_a
dr_9:   ld a, d
        add a, c
        dec a
        ld (cmdbuf + 4), a
        ld a, (iy + 1)
        add a, e
        ld (cmdbuf + 0), a
        ld a, 4                         ; DIX
dr_a:   ld (cmdbuf + 13), a
        xor a
        ld (cmdbuf + 1), a
        ld (cmdbuf + 5), a
        ld (cmdbuf + 9), a
        ld (cmdbuf + 11), a
        ld (cmdbuf + 12), a
        ld a, (pg)
        ld (cmdbuf + 7), a
        ld a, 0x38                      ; LRMM, TIMP
        ld (cmdbuf + 14), a
        call ce
        ld a, (iy + 0)
        ld b, 30
        call wreg
        jp issue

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
sc_1:   ld a, (hl)
        cp 0xFF
        ret z
        inc hl
        call row
        and (hl)
        inc hl
        jr z, sc_2
        ld a, (hl)
        or c
        ld c, a
sc_2:   inc hl
        jr sc_1
kt1:    db 8, 0x10, 1, 8, 0x80, 2, 8, 0x20, 4, 8, 0x40, 8, 8, 0x01, 16, 4, 0x08, 32, 4, 0x01, 64, 3, 0x10, 128, 0xFF
kt2:    db 5, 0x80, 1, 5, 0x20, 2, 2, 0x40, 4, 5, 0x01, 8, 3, 0x01, 16, 5, 0x08, 32, 2, 0x80, 64, 0xFF

objs:   dw 190                          ; Ryu
        db 1, AN_PARADO, 0, 1
        dw T_P_RYU, T_A_RYU
        db 1, 0, 0, 0, 0, 0
        dw 320                          ; Ken
        db 0, AN_PARADO, 0, 1
        dw T_P_KEN, T_A_KEN
        db 1, 0, 0, 0, 0, 0
        dw 0
        db 0, 0, 0, 1
        dw T_P_FX, T_A_FX
        db 0, 0 - 60, 1, 0, 0, 0
        dw 0
        db 0, 0, 0, 1
        dw T_P_FOGO, T_A_FOGO
        db 0, 0 - 60, 1, 0, 0, 0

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
        cp PAGES1 + 2                   ; the stage is there: show it while loading
        jr nz, vi_5
        push bc
        push hl
        push de
        call first_look
        pop de
        pop hl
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
        jp wait_ce
first_look:                             ; the stage alone while the poses load
        xor a
        ld b, 28
        call wreg
        ld a, CAM_MAX / 2
        ld (cam), a
        call stage
        call wait_ce
        ld a, 0x1F
        ld b, 2
        call wreg
        ld a, 0x40
        ld b, 1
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
regs:   db 1, 0x00, 0, 0x0E, 2, 0x1F, 7, 0x00, 8, 0x0A, 9, 0x80, 15, 0, 18, 0, 23, 0, 25, 0, 26, 0, 27, 0, 28, 0, 29, 0, 30, 0, 45, 0, 0xFF
window: dw 0, 0, 255, 1023, 256, 0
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
