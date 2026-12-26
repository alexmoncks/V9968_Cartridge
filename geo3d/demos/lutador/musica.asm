; SPDX-License-Identifier: MIT
; songs of notes for the OPL4 (musicas.py): 16 channels, the voices 8 to 23, and their
; instruments, which come from the ROM to its memory when a fighter is chosen

; the fighter A's song: its instruments begin to load, if they are not here
theme:  ld e, a
        ld a, (obig)
        or a
        ret z
        ld a, (demo)
        or a
        ret nz
        ld a, (mqth)
        dec a
        cp e
        ret z
        ld a, e
        call th_at
        ret z                           ; he has none: the recorded one
        ld a, e
        inc a
        ld (mqth), a
        ld a, (mcur)                    ; the one that plays loses its instruments (the "VS", track 5, does not)
        cp 5
        jr z, th_1
        cp 3
        jr c, th_1
        push hl
        call moff
        ld a, 5
        ld (mcur), a
        pop hl
th_1:   ld de, mqst
        ld bc, 6
        ldir
        ld (opend), hl
        xor a
        ld (ldone), a
        ld a, (vrdy)                    ; the voices and what all songs share come first
        cp 2
        ret nz
        ld hl, 0
        ld (oleft), hl
        ld (oseg), hl
        ret
; HL -> the song A (NWHO: the menus'): its place, 6 bytes, and its instruments; Z: there is none
th_at:  ld l, a
        ld h, 0
        add hl, hl
        ld bc, T_THEME
        add hl, bc
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a
        or h
        ret
; Z: the instruments of the song asked for are here (the first one's come before the voices)
pronta: ld a, (vrdy)
        cp 1
        ret z
        ld a, (oseg)
        ld hl, oseg + 1
        or (hl)
        ld hl, opend
        or (hl)
        inc hl
        or (hl)
        ld hl, oleft
        or (hl)
        inc hl
        or (hl)
        ret
; the next piece of the instruments: NZ: OLEFT and the rest say which
onext:  ld a, (vrdy)
        cp 1
        jr z, on_5
        jr nc, on_2
        ld a, (obig)
        or a
        jr z, on_6
on_2:   ld hl, (oseg)
        ld a, h
        or l
        jr z, on_4
on_3:   ld a, (hl)
        or a
        jr nz, on_1
        ld hl, vrdy
        ld a, (hl)
        or a
        jr nz, on_4
        inc (hl)                        ; now the voices
        ld hl, oimg
        ld de, oleft
        ld bc, 8
        ldir
        inc a
        ret
on_6:   ld a, 2                         ; (little memory: the voices are all)
        ld (vrdy), a
        xor a
        ret
on_5:   ld a, 2
        ld (vrdy), a
on_4:   ld hl, (opend)
        ld (oseg), hl
        ld a, h
        or l
        ret z
        ld de, 0
        ld (opend), de
        jr on_3
on_1:   inc hl
        ld de, obk
        ld bc, 6
        ldir
        ld (oseg), hl
        ld l, a
        ld h, b
        add hl, hl
        add hl, hl
        ld (oleft), hl
        or a
        ret
; the fighter A's song from its beginning; NZ: it is not here
qstart: ld e, a
        ld a, (mqth)
        dec a
        cp e
        ret nz
        ld hl, mqst
        ld a, 3
; the song whose place is at HL, as the track A
qgo:    push af
        push hl
        call moff
        pop hl
        ld de, mqb
        ld bc, 6
        ldir
        xor a
        ld (mqk), a
        ld (mqw), a
        ld a, (bcount)
        ld (mqn), a
        pop af
        ld (mcur), a
        ld (mqon), a
        xor a
        ret
        if SELE
; the menus have their own, as soon as its instruments are here; so has the title after a fight,
; but not after the opening
qmenu:  ld a, (vrdy)
        or a
        ret z
        ld a, (obig)
        or a
        ret z
        ld a, (demo)
        or a
        ret nz
        ld a, (mode)
        cp 3
        ret nc
        ld b, a
        ld a, (mcur)
        cp 4
        ret z
        cp 3
        jr nc, qm_1
        ld a, b
        or a
        ret z
qm_1:   ld a, NWHO                      ; (after a fight they load again)
        call theme
        call pronta
        ret nz
        ld hl, mqst
        ld a, NWHO
        jp qgo
        endif
; silence
qoff:   xor a
        ld (mqon), a
        ld bc, 16 * 256 + 0x70
qo_1:   xor a
        call wave
        inc c
        djnz qo_1
        ret
; once a picture: the blanks gone by since the last time
qrun:
        if SELE
        call qmenu
        endif
        ld a, (mqon)
        or a
        ret z
        ld a, (bcount)
        ld hl, mqn
        ld b, a
        sub (hl)
        ret z
        ld (hl), b
        cp 5
        jr c, qr_1
        ld a, 4
qr_1:   ld b, a
qr_2:   push bc
        call qtick
        pop bc
        djnz qr_2
        ret
qtick:  ld hl, mqk                      ; the notes set at the last blank sound now
        ld a, (hl)
        or a
        jr z, qt_2
        ld (hl), 0
        ld b, a
qt_0:   in a, (0xC4)                    ; (the chip still reads a header)
        and 2
        jr nz, qt_0
        ld hl, mqpan
        ld c, 0x7F
qt_1:   ld a, (hl)
        inc l
        out (0x7E), a
        ld a, (hl)
        inc l
        out (0x7F), a
        djnz qt_1
qt_2:   ld hl, mqw
        ld a, (hl)
        or a
        jr z, qt_3
        dec (hl)
        ret
qt_3:   ld a, (mqb)
        ld (0x7000), a
        ld hl, (mqp)
        ld c, 0x7F                      ; (the data that follow go out from here)
; a command: its low nibble is the channel
qt_4:   ld a, (hl)
        inc hl
        cp 0x10
        jr nc, qt_5
        add a, 0x58                     ; 0x loudness
        out (0x7E), a
        outi
        jp qt_4
qt_5:   cp 0x20
        jr nc, qt_6
        add a, 0x28 - 0x10              ; 1x F number, octave
        out (0x7E), a
        add a, 0x18
        outi
        out (0x7E), a
        outi
        jp qt_4
qt_6:   cp 0x30
        jr nc, qt_7
        add a, 0x70 - 0x20              ; 2x a note: F number, instrument, octave, loudness, position
        ld e, a
        out (0x7E), a
        xor a
        out (0x7F), a
        ld a, e
        sub 0x70 - 0x28
        out (0x7E), a
        outi
qt_n1:  in a, (0xC4)
        and 2
        jr nz, qt_n1
        ld a, e
        sub 0x70 - 0x10
        out (0x7E), a
        outi
        add a, 0x40 - 0x10
        out (0x7E), a
        outi
        add a, 0x58 - 0x40
        out (0x7E), a
        outi
        ld a, (mqk)                     ; it sounds from the next blank on
        ld b, a
        inc a
        ld (mqk), a
        ld a, b
        add a, a
        add a, mqpan & 255
        ld d, mqpan >> 8
        ld b, e
        ld e, a
        ld a, b
        ld (de), a
        inc e
        ld a, (hl)
        inc hl
        or 0x80
        ld (de), a
        jp qt_4
qt_7:   cp 0x40
        jr z, qt_b
        jr nc, qt_w
        add a, 0x70 - 0x30              ; 3x silence
        out (0x7E), a
        xor a
        out (0x7F), a
        jp qt_4
qt_b:   ld a, (mqb)                     ; 40h: the next bank
        inc a
        ld (mqb), a
        ld (0x7000), a
        ld hl, 0x8000
        jp qt_4
qt_w:   inc a
        jr z, qt_l
        dec a                           ; 80h + n: n blanks more
        and 0x7F
        dec a
        ld (mqw), a
        ld (mqp), hl
        ld a, 1
        ld (0x7000), a
        ret
qt_l:   ld hl, (mqlp)                   ; FFh: from the loop on
        ld a, (mqlb)
        ld (mqb), a
        ld (0x7000), a
        jp qt_4
