; SPDX-License-Identifier: MIT
; Copyright (c) 2026 Alex Moncks
; ============================================================================
; sombra.asm - the blue shadow a Super leaves, in the bitmap: as sprites it went
; over the 16 a line and blinked.
;
; While it lasts the stage stands still (camera, animation), and what is on show
; is a copy of the screen: made during the Super's dark opening from the stage's
; layers and strips, clean in the bank SNC, and twice in SNB, one picture on show
; and the other to draw on. A new place or pose: the hidden one gets its old
; box back from the clean one (HMMM) and the shadow (LRMM, TIMP: it mirrors),
; and is shown. When the Super ends the round the two are the rays' instead.
; All of them are pages the fighters' banks do not use (lines 512-1023).
; ============================================================================
SNB:    equ 4                           ; the second bank of the first fighter,
SNC:    equ 11                          ; and of the second
snst:   equ 0xCFD4                      ; 0 the stage itself; 1-13h the copy is being made; 80h it is on show
snsh:   equ 0xCFD5                      ; which of the two
snray:  equ 0xCFD6                      ; 2: halves of the rays each one has
snrec:  equ 0xCFD8                      ; 2 x 8: the shadow in each: x, y, width (0 none), height, SX, SY, bank and SY, mirrored
sndes:  equ 0xCFE8                      ; 8: the shadow of this picture
snfl:   equ 0xCFF0                      ; pictures since they changed
snband: equ 0xCFF1                      ; the next layer or strip
snc:    equ 0xCFF4                      ; 11: a copy: banks, SX, SY (2), DX, DY (2), width, height, ARG, command

; a Super begins: the copy, unless there is one
snapon: ld a, (demo)
        ld hl, snst
        or (hl)
        ret nz
        inc (hl)
        ld a, (stkind)
        ld (snband), a
        ret
; once a picture
sombras:
        ld hl, snst
        ld a, (hl)
        or a
        ret z
        jp m, so_go
        cp 0x10
        jr nc, so_5
        cp 4                            ; the pictures already made have another camera
        jr nc, so_1
        inc (hl)
        ret
so_1:   ld b, 4
so_2:   push bc
        call banda
        pop bc
        jr z, so_3
        djnz so_2
        ret
so_3:   ld a, 0x10
        ld (snst), a
        ret
so_5:   inc (hl)                        ; the clean one to the others, by halves
        ld b, a
        and 3
        rrca
        and 1
        ld c, a
        ld a, b
        ld hl, SNB * 4096 + SNC * 256 + 2 ; (banks, high byte of the line)
        call half
        ld a, (snst)
        cp 0x14
        ret nz
        ld a, 0x80
        ld (snst), a
        xor a
        ld hl, snsh
        ld b, 1 + 2 + 16
so_6:   ld (hl), a
        inc hl
        djnz so_6
        ld (snfl), a
        ret
; half (A bit 0) of the picture at H = banks, L = line / 256, to the picture C
half:   ld (snc + 3), hl                ; (L -> SY's high byte; H for a moment in DX)
        rrca
        ld de, 106 * 256                ; D = lines, E = the first
        jr nc, ha_1
        ld e, 106
ha_1:   ld a, h
        ld (snc), a
        xor a
        ld (snc + 1), a
        ld (snc + 4), a
        ld (snc + 7), a
        ld a, e
        ld (snc + 2), a
        ld (snc + 5), a
        ld a, c
        add a, 2
        ld (snc + 6), a
        ld a, d
        ld (snc + 8), a
hmmm:   ld hl, 0xD000                   ; ARG = 0
        ld (snc + 9), hl
; the copy SNC to the queue
fila:   call qnew
        ld de, snc
        ex de, hl
        ldi                             ; the banks
        call fila_1                       ; SX, SY
        call fila_1                       ; DX, DY
        ld a, (hl)                      ; NX, 0 = 256
        ldi
        cp 1
        ld a, 0
        rla
        ld (de), a
        inc de
        ldi                             ; NY
        xor a
        ld (de), a
        inc de
        ld (de), a                      ; CLR
        inc de
        ldi
        ldi
        jp pump
fila_1:   ldi
        xor a
        ld (de), a
        inc de
        ldi
        ldi
        ret
; the next layer or strip to the clean picture; Z: there are no more
banda:  ld hl, snband
        ld a, (stns)
        add a, 2
        cp (hl)
        ret z
        ld a, (hl)
        inc (hl)
        ld bc, YH                       ; B = first line, C = lines, E = offset
        ld e, b
        or a
        jr z, bn_3                      ; the city
        ld c, a
        push af
        ld a, (cam)
        call off_ptr
        pop af
        ld b, 0
        add hl, bc
        ld e, (hl)
        dec a
        jr nz, bn_1
        ld a, (stkind)                  ; all that is above the floor
        or a
        jr nz, bn_0
        ld b, YH
bn_0:   ld a, (styc)
        sub b
        ld c, a
        jr bn_3
bn_1:   dec a                           ; a strip
        ld b, a
        add a, a
        add a, b
        add a, a
        ld hl, styc
        add a, (hl)
        ld b, a
        ld c, STRIP
        ld a, 212
        sub b
        cp c
        jr nc, bn_3
        ld c, a
bn_3:   ld hl, SNC * 16 + 1             ; L = banks, H = the picture's place
        ld a, (stkind)
        or a
        jr z, bn_4
        ld a, (stbank)
        or SNC * 16
        ld l, a
        ld a, (stpic)
        add a, a
        ld h, a
bn_4:   ld a, l
        ld (snc), a
        ld a, e
        ld (snc + 1), a                 ; SX = the offset
        ld a, b
        ld (snc + 2), a
        ld (snc + 5), a
        ld a, h
        ld (snc + 3), a
        xor a
        ld (snc + 4), a
        sub e
        ld (snc + 7), a                 ; 256 - offset
        ld a, 2
        ld (snc + 6), a
        ld a, c
        ld (snc + 8), a
        push de
        call hmmm
        pop de
        ld a, e
        or a
        jr z, bn_5
        ld (snc + 7), a                 ; and the rest from the page on the right
        neg
        ld (snc + 4), a
        xor a
        ld (snc + 1), a
        ld hl, snc + 3
        inc (hl)
        call hmmm
bn_5:   or 1
        ret
; the copy is on show
so_go:  xor a
        ld (sndes + 2), a
        ld a, (superf)
        or a
        jr nz, sg_0
        ld ix, (superw)
        ld a, (ix + O_ANIM)
        cp AN_SUPER
        call z, sodes
sg_0:   ld a, (snsh)
        xor 1
        ld c, a                         ; C = the hidden one
        ld b, 0
        ld hl, snray
        add hl, bc
        ld a, (sfin)
        or a
        jr z, sg_2
        ld a, (hl)                      ; the rays: they come first
        cp 2
        jr nc, sg_1
        inc (hl)
        push bc
        push af
        ld a, c
        add a, 2
        ld l, a
        ld h, SNB * 16 + 1
        pop af
        push af
        call half
        pop af
        pop bc
        or a
        ret z
        push bc                         ; whole, and with no shadow
        call rec_of
        inc hl
        inc hl
        ld (hl), 0
        pop bc
sg_1:   ld a, (snsh)                    ; they change every four pictures
        ld e, a
        ld d, 0
        ld hl, snray
        add hl, de
        ld a, (hl)
        cp 2
        jr nz, sg_4
        ld hl, snfl
        inc (hl)
        ld a, (hl)
        cp 4
        ret c
        jr sg_4
sg_2:   ld a, (snsh)                    ; the stage: only if the shadow changed
        push bc
        ld c, a
        call rec_of
        pop bc
        ld de, sndes
        ld b, 8
        ld a, (de)
sg_3:   ld a, (de)
        cp (hl)
        jr nz, sg_4
        inc hl
        inc de
        djnz sg_3
        ret
sg_4:   ld b, 0
        push bc
        call rec_of
        ld a, (hl)                      ; the box it had, clean again
        ld (snc + 1), a
        ld (snc + 4), a
        inc hl
        ld a, (hl)
        ld (snc + 2), a
        ld (snc + 5), a
        inc hl
        ld a, (hl)
        ld (snc + 7), a
        or a
        jr z, sg_6
        inc hl
        ld a, (hl)
        ld (snc + 8), a
        ld a, c
        add a, 2
        ld (snc + 6), a
        ld de, (SNB * 16 + SNC) * 256 + 2
        ld b, a
        ld a, (sfin)
        or a
        jr z, sg_5
        ld d, SNB * 16 + 1
        ld e, b
sg_5:   ld a, d
        ld (snc), a
        ld a, e
        ld (snc + 3), a
        call hmmm
sg_6:   pop bc
        push bc
        ld a, (sndes + 2)
        or a
        jr z, sg_8
        ld (snc + 7), a                 ; the shadow
        ld d, a
        ld a, c
        add a, 2
        ld (snc + 6), a
        ld a, (sndes + 6)
        ld e, a
        and 3
        ld (snc + 3), a
        ld a, e
        rrca
        rrca
        rrca
        rrca
        and 15
        or SNB * 16
        ld (snc), a
        ld hl, (sndes + 4)
        ld a, l
        ld (snc + 1), a
        ld a, h
        ld (snc + 2), a
        ld hl, (sndes)
        ld a, h
        ld (snc + 5), a
        ld a, (sndes + 3)
        ld (snc + 8), a
        ld a, (sndes + 7)
        or a
        ld e, a
        ld a, l
        jr z, sg_7
        add a, d                        ; mirrored: from its right side
        dec a
        ld e, 4
sg_7:   ld (snc + 4), a
        ld d, 0x38                      ; LRMM, TIMP
        ld (snc + 9), de
        call fila
sg_8:   pop bc
        ld a, c
        ld (snsh), a
        call rec_of
        ex de, hl
        ld hl, sndes
        ld bc, 8
        ldir
        xor a
        ld (snfl), a
        ret
; HL -> the shadow of the picture C
rec_of: ld a, c
        add a, a
        add a, a
        add a, a
        add a, snrec & 255
        ld l, a
        ld h, snrec >> 8
        ret
; SNDES = the shadow of the fighter IX, 18 dots behind him
sodes:  ld a, (ix + O_WHO)
        call partof
        ld b, 0
        call whole
        ret nz                          ; (not loaded yet)
        call posture
        push af
        call column
        ld a, (iy + 7)
        call line_y
        ld a, (ix + O_WHO)
        add a, a
        ld e, a
        ld d, 0
        ld hl, T_SOMB
        add hl, de
        ld e, (hl)
        inc hl
        ld d, (hl)
        ex de, hl
        pop af
        ld de, 8
        ld b, NSOMB
som_1:   cp (hl)                         ; 8 bytes: pose, bank, SX, SY (2), width, height, empty columns
        jr z, som_2
        add hl, de
        djnz som_1
        ret
som_2:   push hl
        pop iy
        ld e, (iy + 5)                  ; E = width, C = SX
        ld c, (iy + 2)
        ld a, (ix + O_MIR)
        and 1
        ld (sndes + 7), a
        ld hl, 18
        jr z, som_3
        ld a, (iy + 7)
        sub l
        ld l, a
        sbc a, a
        ld h, a
som_3:   push de
        ld de, (wx)
        add hl, de
        pop de
        bit 7, h                        ; cut on the left
        jr z, som_4
        ld a, l
        add a, e
        ret nc
        ret z
        ld b, a                         ; what is left
        ld a, (sndes + 7)
        or a
        jr nz, som_5
        ld a, c
        sub l
        ld c, a
som_5:   ld e, b
        ld l, 0
        jr som_6
som_4:   ld a, h
        or a
        ret nz
        ld a, l                         ; on the right
        add a, e
        jr nc, som_6
        ld b, a                         ; so much
        ld a, e
        sub b
        ret z
        ld e, a
        ld a, (sndes + 7)
        or a
        jr z, som_6
        ld a, c
        add a, b
        ld c, a
som_6:   ld a, l
        ld (sndes), a
        ld a, c
        ld (sndes + 4), a
        push de
        ld e, (iy + 3)
        ld d, (iy + 4)
        ld c, (iy + 6)                  ; C = lines
        ld hl, (wy)
        inc hl
        bit 7, h
        jr z, som_7
        ld a, l                         ; above the screen
        add a, c
        jr nc, som_9
        jr z, som_9
        ld c, a
        ex de, hl
        or a
        sbc hl, de
        ex de, hl
        ld l, 0
som_7:   ld a, l
        ld (sndes + 1), a
        ld a, c
        ld (sndes + 3), a
        ld a, e
        ld (sndes + 5), a
        ld a, (ix + O_BANK)
        add a, (iy + 1)
        rlca
        rlca
        rlca
        rlca
        or d
        ld (sndes + 6), a
        pop de
        ld a, e
        ld (sndes + 2), a
        ret
som_9:   pop de
        ret
