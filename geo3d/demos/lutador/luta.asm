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
SPLITNOP:   equ 0
GAUGEMAX:   equ 192                 ; the Super's gauge: three levels
NIVEL:      equ 64
TEMPO:      equ 45                  ; blanks each unit of the clock lasts
LMAX:       equ 85                  ; dots of a full life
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
hold:       equ 0xC008          ; the pad of the fighter being handled: 0 left 1 right 2 up 3 down
hit:        equ 0xC009
hold2:      equ 0xC00A          ; 0 punch 1 kick 2, 3 strong 4 Hadouken 5 Shoryuken 6 Tatsumaki 7 Super
hit2:       equ 0xC00B
cam:        equ 0xC00C
farn:       equ 0xC00D
fart:       equ 0xC00E
aion:       equ 0xC00F
shown:      equ 0xC010          ; 0 / 1: city place, attribute and scroll tables on show
hid:        equ 0xC011          ; the others
sptr:       equ 0xC012          ; 2: next entry of the scroll table on show
pads:       equ 0xC05C          ; 2 x 4, at each pad: held directions, blows; just pressed; kept from a stop
sys:        equ 0xC064          ; space, N, TAB, G: held, just pressed
syshit:     equ 0xC065
introt:     equ 0xC066          ; blanks before the fight begins
aiguard:    equ 0xC067          ; Ken's mind about the attack under way: 0 none yet, 1 guard, 2 not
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
sfnlo:      equ 0xC160          ; pitch of the samples
sfnhi:      equ 0xC161
isrf:       equ 0xC162          ; 1: an interrupt has been
mode:       equ 0xC163          ; 0 title 1 fighters 2 stage 3 fight
modereq:    equ 0xC164          ; the mode to go to, plus 1
who1:       equ 0xC165          ; 0 Ryu 1 Ken
who2:       equ 0xC166
stage:      equ 0xC167          ; 0 day 1 dusk 2 night
conf1:      equ 0xC168          ; 1: chosen
conf2:      equ 0xC169
mtimer:     equ 0xC16A
blank:      equ 0xC16B          ; pictures until the screen is lit
prevd1:     equ 0xC16C          ; the pads' directions in the last picture
prevd2:     equ 0xC16D
newd1:      equ 0xC16E          ; directions just pressed
newd2:      equ 0xC16F
rpg:        equ 0xC170          ; frame: page, pattern, 
rpt:        equ 0xC171
rth:        equ 0xC172          ; and thickness
mdelay:     equ 0xC173
hlow:       equ 0xC068          ; the blow must be guarded low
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
O_BANK:     equ 24              ; fighters: the bank of his poses
O_ME:       equ 25
O_WHO:      equ 23              ; fighters: 0 Ryu 1 Ken
O_BACK:     equ 26              ; he holds back: he guards
O_H1:       equ 27              ; the last four directions, newest first (numpad, facing right)
O_HT:       equ 31              ; blanks since the last one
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
; sound
opl:        equ 0xC06A          ; 1: an OPL4 with sample memory
mticks:     equ 0xC06B          ; blocks of music the OPL4 has played and we have not replaced
mbank:      equ 0xC06C          ; next block of music: bank,
mptr:       equ 0xC06D          ; 2: address,
mcnt:       equ 0xC06F          ; blocks left in the bank,
mleft:      equ 0xC070          ; 2: and before the loop
mslot:      equ 0xC072          ; place in the ring, address (low 16 bits)
maddr:      equ 0xC073          ; 2
vslot:      equ 0xC075          ; last OPL4 voice used, 1-7
vkon:       equ 0xC076          ; voices to start at the next picture, a bit each
wtop:       equ 0xC077          ; samples from this one on do not fit
mrem:       equ 0xC079          ; quarters left of the block being written
tarm:       equ 0xC07A          ; 1: the OPL4's timer may interrupt (from the blank to MASKL)
MASKL:      equ 70
tseen:      equ 0xC07B          ; blanks since its last interrupt
wins1:      equ 0xC07C          ; rounds won, 0-2
wins2:      equ 0xC07D
round:      equ 0xC07E          ; 1-3
champt:     equ 0xC07F          ; blanks left of the winner's picture
SPEED1: equ 1600                       ; (1494 turns at 3.58 MHz, 2260 at 5.37)
PCMW:       equ 22
PCMI:       equ 19              ; the time an interrupt takes, in the same turns
pcmreq:     equ 0xC078          ; digitised voice for the PSG: 1-4
queue:      equ 0xC500          ; 16 bytes a command: R#30, R#32-R#46
im2tab:     equ 0xC800
tab26:      equ 0xCB00          ; and 27 at CC00: R#26, R#27 for an offset
hudd:       equ 0xC04C          ; tables that still lack the bars' last change
camn:       equ 0xC04D          ; the camera of the next picture
places:     equ 0xC058          ; 2 x 2: camera and smoke drawn in each city place
tpl:        equ 0xC050          ; 8: a sprite's attributes
; the opening and the loading in parts (abertura.asm)
demo:   equ 0xC180                      ; 0 no 1 a scene 2 a fight 3 the title comes, nothing goes dark
bcount: equ 0xC181                      ; blanks
blast:  equ 0xC182                      ; those the script has used
obank:  equ 0xC183                      ; next record
optr:   equ 0xC184                      ; 2
satb:   equ 0xC186                      ; bank of the sprites being made
osb:    equ 0xC187                      ; the picture being made: R#29,
osr2:   equ 0xC188                      ; R#2,
osr25:  equ 0xC189                      ; R#25,
osr23:  equ 0xC18A                      ; and from here as in the record: R#23, R#26, R#27, line, R#26, R#27
opal:   equ 0xC190                      ; palette that waits for the blank: bank or 0,
opalp:  equ 0xC191                      ; 2: address,
opal1:  equ 0xC193                      ; first colour,
opaln:  equ 0xC194                      ; how many
ddur:   equ 0xC195                      ; 2: blanks left of the fight
dptr:   equ 0xC197                      ; 2: next keys
dtime:  equ 0xC199
dpad:   equ 0xC19A                      ; 4: keys held: directions, blows; twice
didle:  equ 0xC19E                      ; 2: pictures of the title without a key
mute:   equ 0xC1A0
lpos:   equ 0xC1A9                      ; 2: place in the page being loaded
lbank:  equ 0xCF50                      ; 5: its bank (bit 7: 20 lines, bit 6: packed), its page of VRAM, address
lbusy:  equ 0xCF55                      ; 1: a page is open
zsrc:   equ 0xCF56                      ; 2: unpacking: from here,
zdst:   equ 0xCF58                      ; 2: to here
spl:    equ 0xCF5A                      ; a Z80 faster than 3.58 MHz: turns of the wait before a split, 0 = none
pcmw:   equ 0xCF5B                      ; and the digitised voice's waits: the first,
pcmwi:  equ 0xCF5C                      ; the same after an interrupt,
pcmn:   equ 0xCF5D                      ; the second
ZBUF:   equ 0xE000                      ; 4 KB
lwait:  equ 0xC1AE                      ; 1: 2 KB at a time
lheld:  equ 0xC1C6                      ; 1: NEED had to load something
ldone:  equ 0xC1C8                      ; 1: everything is in its place
lopen:  equ 0xC1C9                      ; and the one the open page belongs to
lseg:   equ 0xC1C7                      ; the part being loaded
oleft:  equ 0xC1AF                      ; 2: OPL4 samples: pieces of 128 bytes left,
obk:    equ 0xC1B1                      ; bank,
oadr:   equ 0xC1B2                      ; 2: address there
owav:   equ 0xC1B4                      ; 3: address in the sample memory, high byte first
mcur:   equ 0xC1B7                      ; the track that plays + 1
mloop:  equ 0xC1B8                      ; 6: where it goes on when it ends (as mbank ... mleft)
datt:   equ 0xC1BE                      ; a piece being placed: set, mirror, veil,
dpx:    equ 0xC1BF                      ; 2: x,
dpy:    equ 0xC1C1                      ; 2: y,
dmw:    equ 0xC1C3                      ; width - 16
dcnt:   equ 0xC1C4
wclo:   equ 0xC1CA                      ; 1: the new clothes' colours wait for the picture that wears them
mon:    equ 0xC1C5                      ; 1: the ring is playing
orec:   equ 0xCE00                      ; 256
segs:   equ 0xCF00                      ; 13 x 4: T_SEG, with the stages of the two slots
lidx:   equ 0xCF40                      ; 13: pages begun, each part
; the stage on show (arenas.py), from its bank
stv:    equ 0xCD00
stkind: equ 0xCD00                      ; 0 with a city behind, 1 flat
styc:   equ 0xCD01                      ; first line of the floor
stns:   equ 0xCD02                      ; its strips
stcam:  equ 0xCD03                      ; the camera's last place
stnf:   equ 0xCD04                      ; pictures of the animation,
strate: equ 0xCD05                      ; blanks each
stx1:   equ 0xCD06                      ; 2: where the fighters begin
stx2:   equ 0xCD08                      ; 2
stbank: equ 0xCD0A                      ; bank of a flat stage's pictures,
stseg:  equ 0xCD0B                      ; and its part
stpic:  equ 0xCD0E                      ; which of its two pictures a flat stage shows
mqon:   equ 0xCF70                      ; not 0: a song of notes plays (musica.asm)
mqb:    equ 0xCF71                      ; its place: bank,
mqp:    equ 0xCF72                      ; 2: address,
mqlb:   equ 0xCF74                      ; and that of its loop
mqlp:   equ 0xCF75                      ; 2
mqst:   equ 0xCF77                      ; 6: the same, of the song whose instruments are here
mqth:   equ 0xCF7D                      ; whose it is + 1
mqw:    equ 0xCF7E                      ; blanks to wait
mqn:    equ 0xCF7F                      ; BCOUNT when it was last looked at
mqk:    equ 0xCF80                      ; notes about to sound
oseg:   equ 0xCF82                      ; 2: next piece of the instruments, 0 = none
vrdy:   equ 0xCF84                      ; the OPL4's memory has 0 nothing 1 what all songs share 2 and the voices
oimg:   equ 0xCFB0                      ; 8: where the voices go on: OLEFT, OBK, OADR, OWAV
obig:   equ 0xCF85                      ; 1: it has 512 KB
mqpan:  equ 0xCF90                      ; 16 x 2: their registers 70h-7Fh and what goes there
lalt:   equ 0xCF87                      ; pieces of the menus' music since the last page of a fighter
opend:  equ 0xCF88                      ; 2: the list that waits its turn
onow:   equ 0xCF86                      ; 1: somebody waits for the OPL4's memory
tmr:    equ 0xCFB8                      ; the clock, 99-0,
tmrc:   equ 0xCFB9                      ; blanks to its next step
tmrs:   equ 0xCFBA                      ; and what the screen shows
tover:  equ 0xCFBB                      ; the round ended by time: 1, 2 a draw
lag1:   equ 0xCFBC                      ; 3: the life still in red, blanks before it goes, the life last seen
lag2:   equ 0xCFBF                      ; 3
bseen:  equ 0xCFC4                      ; 6: clock, lives, gauges as last seen; 1: the bars still move
hudn:   equ 0xCFCA                      ; 1: the gauges were drawn again
sfin:   equ 0xCFCB                      ; 1: a Super ended the round: rays behind, no bars
vst:    equ 0xCFCD                      ; blanks left of the "VS" screen
faixa:  equ 0xCFD0                      ; 3: the colour of the winner's band
arc:    equ 0xCD10                      ; 1: the ladder, against the computer (fases.asm)
fase:   equ 0xCD11                      ; its stage, 0-7
mdyn:   equ 0xCD12                      ; 1: the menu on show is made again and again
mshow:  equ 0xCD13                      ; which of its two pages is on show
mpic:   equ 0xCD14                      ; 1: the wallpaper was the last thing copied
mscr:   equ 0xCD15                      ; the wallpaper's first line
mpal:   equ 0xCD16                      ; its colours,
mpalt:  equ 0xCD17                      ; and pictures since they changed
zt:     equ 0xCD18                      ; the light's place in the Z, 0 = none
cont:   equ 0xCD19                      ; "CONTINUA?": seconds left
contt:  equ 0xCD1A
adiant: equ 0xCD23                      ; 1: the winner's screen: STAGE and WHO2 are the next fight's
curto:  equ 0xCD24                      ; 1: BGLOAD does 128 bytes at a time
mfalta: equ 0xCD22                      ; not 0: the next fight is not all here
hbuf:   equ 0xCD30                      ; address and 8 bytes each: what FAR8 brings; f2's from CD50 on
sbuf:   equ 0xCD3A
pbuf:   equ 0xCD44
mvai:   equ 0xCD1B                      ; not 0: he wants to go on
b1h:    equ 0xCD1C                      ; 2
b1a:    equ 0xCD1E
b1t:    equ 0xCD20                      ; 2
vmub:   equ 0xCFFF                      ; BCOUNT when it was last looked at
vmus:   equ 0xCFF2                      ; 2: blanks until the fight's song takes the place of the "VS" one
frase:  equ 0xCFCE                      ; which of his two phrases the winner says
sombra: equ 0xCFCC                      ; not 0: the Super's blue shadows have their colours; pictures they last
hudf:   equ 0xCFC2                      ; tables that lack all of the bars' sprites
cells:  equ 0xCF64                      ; 4: the fighters in the parts 3 to 6
slots:  equ 0xCD0C                      ; 2: stages in the banks 12-13 and 14-15
toff:   equ 0xD000                      ; 4096: offsets of the strips, 16 a camera
NHUD:   equ 38
NDYN:       equ 14              ; the first ones, which change
HUDB:       equ NHUD * 8

        org 0x4000
        db "AB"
        dw init, 0, 0, 0
        ds 6, 0
        db "ASCII16X"                  ; ASCII16-X: more than 256 banks; bits 8 to 11 of the bank go in the address
        include "../../tools/mapper_tag_ascii16.asm"
init:   di
        ld sp, 0xF1C0                   ; (over the unpacking buffer, under what a disk uses)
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
        ld a, 2
        ld (satb), a
        if OPL
        call opl_init
        endif
        ld a, 1
        ld (who2), a
        ld (fart), a
        ld hl, 0xFFFF
        ld (slots), hl
        ld (cells), hl
        ld (cells + 2), hl
        ld hl, T_SEG
        ld de, segs
        ld bc, 4 * NSEG
        ldir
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
        ld a, MASKL
        ld (sched + 3), a
        xor a
        ld (sched + 2), a
        ld (sched + 4), a
        ld (sched + 5), a
        ld (sched + 126), a
        ld a, 3
        ld (sched + 125), a
        ld a, 0xFF
        ld (sched + 6), a
        ld a, 0x3F
        ld (sched), a
        ld a, 0x25
        ld (sched + 127), a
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
        ld a, 47                        ; LRMM: 1:1, in the whole bank
        ld b, 17
        call wreg
        ld hl, vi_w
        ld bc, 12 * 256 + VDP_IND
        otir
        ld a, 0x1E                      ; line interrupts
        ld b, 0
        call wreg
        ld a, 0x20                      ; dark, blank interrupts
        ld b, 1
        call wreg
        ld a, 2
        ld b, 15
        call wreg
        ei
        call speed
        if ABERT                        ; the first page has the first scene's sprites
ini_1:   xor a
        call lchunk
        ld a, (lbusy)
        or a
        jr nz, ini_1
        call abre
        else
        ld a, 1
        ld (modereq), a
        endif

main:   ld a, (ready)                   ; the last picture is on show?
        or a
        jr z, mn_go
        if OPL
        call feed                       ; time to spare: music, and what is not loaded yet
        endif
        call bgload
        jr main
; the menus, while something is missing: every other blank, and the rest of the time for loading
mn_w:   ld a, (ldone)
        ld hl, modereq
        or (hl)
        jr nz, mn_g
        ld a, (mdyn)                    ; (fases.asm's screens move: every blank, but when the next fight is missing)
        ld hl, mfalta
        dec a
        or (hl)
        jr z, mn_g
        ld a, (mode)
        dec a
        cp 2
        jr nc, mn_g
        ld a, (bcount)
        rrca
        jr nc, mn_g
        if OPL
        call feed
        endif
        call bgload
        jr main
mn_go:  ld a, (opal)
        or a
        call nz, paleta
        jr mn_w
mn_g:
        ld a, (wclo)
        or a
        jr z, mn_h
        xor a
        ld (wclo), a
        call dress
        ld a, (mdyn)
        or a
        call nz, fa_4
mn_h:
        ld a, (modereq)
        or a
        call nz, change
        ld a, (blank)
        or a
        jr z, mn_l
        dec a
        ld (blank), a
        jr nz, mn_l
        ld a, 0x60                      ; the first pictures are ready: light
        ld b, 1
        call wregi
mn_l:   ld a, (shown)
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
        ld a, (mode)
        cp 3
        jp nz, mn_k
        ld a, (stkind)
        or a
        jp nz, mn_k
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
        if OPL
        call opl_run
        call pump
        endif
        ld a, (mode)
        cp 3
        jr z, mn_f
        if ABERT
        cp 4
        jr nz, mn_e
        call cena
        jr mn_4
mn_e:
        endif
        call menu
        jr mn_4
mn_f:
        if ABERT
        ld a, (demo)
        cp 2
        jr nz, mn_d
        call dkeys
        call logic
        jr mn_4
mn_d:
        endif
        ld a, (syshit)
        bit 0, a
        jr z, mn_1
        ld a, (paused)
        xor 1
        ld (paused), a
mn_1:   ld a, (syshit)
        bit 1, a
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
        call mn_x
        ld a, (qn)
        or a
        jr nz, mn_5
mn_6:   in a, (VDP_CTRL)
        rrca
        jr nc, mn_7
        call mn_x
        jr mn_6
; the VDP copies a menu's wallpaper: meanwhile, the loading
mn_x:   ld a, (mdyn)
        or a
        ret z
        ld (curto), a                   ; (by small pieces: the VDP waits for PUMP)
        call bgload
        xor a
        ld (curto), a
        ret
mn_7:
        call attributes
        ld a, 1
        ld (ready), a
        jp main

; the code of fases.asm, in its bank: menus, sprites, a screen's beginning, a match's end
fa_0:   ld hl, 0x8000
        jr fa_g
fa_1:   ld hl, 0x8003
        jr fa_g
fa_2:   ld hl, 0x8006
        jr fa_g
fa_3:   ld hl, 0x8009
        jr fa_g
fa_4:   ld hl, 0x800C
        jr fa_g
fa_5:   ld hl, 0x800F
fa_g:   ld a, CODEBANK
        ld (0x7000), a
        call fa_h
        ld a, 1
        ld (0x7000), a
        ret
fa_h:   jp (hl)
; from there, a routine of here that reads the tables: CALL B1, DW routine. All registers go through
b1:     ld (b1h), hl
        ld (b1a), a
        pop hl
        ld a, (hl)
        inc hl
        ld (b1t), a
        ld a, (hl)
        inc hl
        ld (b1t + 1), a
        push hl
        ld a, 1
        ld (0x7000), a
        ld hl, b1_r
        push hl
        ld hl, (b1t)
        push hl
        ld hl, (b1h)
        ld a, (b1a)
        ret
b1_r:   push af
        ld a, CODEBANK
        ld (0x7000), a
        pop af
        ret
; the digit A at wx, wy
digito: ld l, a
        ld h, 0
        add hl, hl
        ld de, T_REL
        add hl, de
        ld a, (hl)
        ld (wpg), a
        inc hl
        ld a, (hl)
        ld (wpat), a
        ld hl, 16 * 256 + 1
        ld (wn), hl
        ld a, 16
        ld (wmy), a
        xor a
        ld (wat), a
        ld (wsz), a
        jp place
vi_w:   dw 256, 0, 0, 0, 255, 1023
wreg:   out (VDP_CTRL), a
        ld a, b
        or 0x80
        out (VDP_CTRL), a
        ret

; the same with the interrupts on: they wait 8 us at most (a late split shows a wrong line)
wregi:  set 7, b
        di
        out (VDP_CTRL), a
        ld a, b
        out (VDP_CTRL), a
        ei
        ret

; ---------------------------------------------------------------- interrupts
; how fast the Z80 is: turns of a loop from one blank to the next, 1494 or so at 3.58 MHz. The
; split must come at the same instant after the interrupt, however fast the way to it is
speed:  ld hl, bcount
        ld a, (hl)
sp_a:   cp (hl)
        jr z, sp_a
        ld b, (hl)
        ld hl, 0
sp_b:   inc hl
        ld a, (bcount)
        cp b
        jr z, sp_b
        ld (0xCF5E), hl                 ; (for the tests)
        ld de, SPEED1
        or a
        sbc hl, de
        jr c, sp_c
        ld a, h
        or a
        jr z, sp_c                      ; less than 18% more: as it is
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
sp_c:   xor a
        ld (spl), a
        ld a, PCMW
        ld (pcmw), a
        ld a, PCMW - PCMI
        ld (pcmwi), a
        ld a, 17
        ld (pcmn), a
        ret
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
        ; the next line ends some 230 cycles after the interrupt: R#26 and R#27
        ; change there, as close to each other as can be (28 cycles)
        ; (testar_luta.py shows a wrong line where this is early or late)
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
        ds SPLITNOP, 0                  ; NOPs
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
        ld a, (tarm)                    ; (after the first line only)
        or a
        jr z, is_e
        in a, (0xC4)
        and 0x20
        call nz, tick
        ld a, 4
        out (0xC4), a
        ld a, 0x62                      ; the timer goes on in silence
        out (0xC5), a
        xor a
        ld (tarm), a
is_e:   ld a, 1
        ld (isrf), a
        ld a, 2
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
        jr c, is_b
        ld a, (opl)                     ; the OPL4's timer: one block played
        or a
        jr z, is_e
        in a, (0xC4)
        and 0x20
        jr z, is_e
        call tick
        jr is_e
; a block of the music is over. Most ends fall where the timer is masked: the blanks
; since the last one seen tell how many (20.68 ms a block, 16.69 ms a blank, and the
; open part is 7.6 ms: never in doubt)
tick:   ld a, 4
        out (0xC4), a
        ld a, 0x80
        out (0xC5), a
        ld a, (tseen)
        and 15
        add a, tk_t & 255
        ld l, a
        ld a, 0
        adc a, tk_t >> 8
        ld h, a
        ld a, (mticks)
        add a, (hl)
        ld (mticks), a
        xor a
        ld (tseen), a
        ret
tk_t:   db 0, 1, 2, 2, 3, 4, 5, 6, 6, 7, 8, 9, 10, 10, 11, 12
is_b:   ld hl, bcount
        inc (hl)
        ld a, (opl)
        or a
        jr z, is_c
        ld (tarm), a
        ld hl, tseen
        inc (hl)
        ld a, 4
        out (0xC4), a
        ld a, 0x80                      ; an end while masked may have been kept: forget it
        out (0xC5), a
        ld a, 4
        out (0xC4), a
        ld a, 0x42                      ; timer 2 may interrupt
        out (0xC5), a
is_c:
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
        push hl
        or 127
        ld l, a
        ld a, (hl)                      ; the bank on show
        out (VDP_CTRL), a
        ld a, 0x80 + 29
        out (VDP_CTRL), a
        dec l
        ld a, (hl)
        out (VDP_CTRL), a
        ld a, 0x80 + 23
        out (VDP_CTRL), a
        dec l
        ld a, (hl)
        out (VDP_CTRL), a
        ld a, 0x80 + 25
        out (VDP_CTRL), a
        pop hl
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
        jp is_e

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
        ld a, (hl)
        ld b, 30
        call wregi
        ld a, 32
        ld b, 17
        call wregi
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
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ld de, toff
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
        push de
        ld a, e
        or 127
        ld e, a
        ld a, (mode)
        if ABERT
        cp 4
        jr nz, sc_c
        ld a, (osb)
        ld (de), a
        dec e
        ld a, (osr23)
        ld (de), a
        dec e
        ld a, (osr25)
        ld (de), a
        pop de
        ld a, (osr2)
        ld (de), a
        inc de
        ld hl, osr23 + 1
        ldi
        ldi
        ld a, MASKL
        ld (de), a
        inc de
        ld hl, osr23 + 1
        ld bc, 5
        ldir
        ld a, 0xFF
        ld (de), a
        ret
sc_c:
        endif
        cp 3
        jr z, sc_k
        ld a, (mdyn)                    ; the bank on show: the menus' 5,
        or a
        ld a, 0x25
        jr z, sc_b
        ld a, 0x20 + SNB                ; or that of the pages always made again,
        jr sc_b
sc_k:   ld a, (snst)                    ; the copy with a Super's shadow,
        rlca
        ld a, 0x20 + SNB
        jr c, sc_b
        ld a, (sfin)
        or a
        ld hl, stkind
        jr nz, sc_d
        bit 0, (hl)
        jr z, sc_d
        ld a, (stbank)                  ; a flat stage's,
        or 0x20
        jr sc_b
sc_d:   ld a, 0x21                      ; or 1: the city, the Super's background
sc_b:   ld (de), a
        dec e
        xor a                           ; R#23, R#25
        ld (de), a
        dec e
        ld a, 3
        ld (de), a
        pop de
        ld a, (mode)
        cp 3
        jr z, sc_f
        ld a, (mdyn)
        or a
        ld a, (mshow)
        jr nz, sc_e
        ld a, (mode)
        cp 2
        ld b, 0x7F
        jr z, sc_a
        ld b, 0x3F
sc_a:   ld c, a
        ld a, b
        ld (de), a
        inc de
        ld a, c
        and 1                           ; the fighters' picture is on the right
        rrca
        rrca
        rrca
        ld (de), a
        ld c, a
        inc de
        call sc_m
        ld a, 0xFF
        ld (de), a
        ret
sc_f:   ld a, (snst)
        rlca
        ld a, (snsh)
        jr c, sc_e
        ld a, (sfin)
        or a
        jr z, sc_n
        ld a, (frame)
        rrca
        rrca
sc_e:   add a, a
        add a, a
        ld b, a
        ld a, 0x7F                      ; the Super's background, two pictures
        ld (de), a
        inc de
        ld a, b
        and 4
        rlca
        rlca
        rlca
        ld (de), a
        ld c, a
        inc de
        call sc_m
        ld a, 0xFF
        ld (de), a
        ret
; a first line that changes nothing: there the OPL4's timer is masked
sc_m:   xor a                           ; R#27
        ld (de), a
        inc de
        ld a, MASKL
        ld (de), a
        inc de
        ld a, c
        ld (de), a
        inc de
        xor a
        ld (de), a
        inc de
        ret
sc_n:   ld a, (stkind)
        or a
        jr nz, sc_g
        ld a, 0x3F
        ld (de), a
        inc de
        ld a, (hid)
        rrca
        rrca
        rrca
        ld (de), a                      ; R#26 = 0 or 32: the city's place
        ld c, a
        inc de
        call sc_m
        ld a, YH - 2
        ld (de), a
        inc de
        push de
        ld a, (cam)
        call off_ptr
        pop de
        inc hl
sc_h:   ld a, (stns)
        inc a
        ld b, a
        ld a, (styc)
        sub 2
        ld c, a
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
; flat: the picture's page, all of it at the background's place, then the floor's strips
sc_g:   ld a, (stpic)
        rrca
        ld a, 0x3F
        jr nc, sc_i
        ld a, 0x7F
sc_i:   ld (de), a
        inc de
        push de
        ld a, (cam)
        call off_ptr
        pop de
        inc hl
        ld c, (hl)
        ld b, tab26 >> 8
        ld a, (bc)
        ld (de), a
        inc de
        inc b
        ld a, (bc)
        ld (de), a
        inc de
        ld a, MASKL
        ld (de), a
        inc de
        jr sc_h

; ---------------------------------------------------------------- sprites
sprites:
        ld a, (mode)
        cp 4
        ret z
        cp 3
        jp nz, msprites
        call bars
        ld a, (sombra)                  ; the stage itself again
        or a
        jr nz, sp_4
        ld (snst), a
sp_4:   ld hl, satbuf + HUDB
        ld (satp), hl
        ld a, (vst)
        or a
        jp nz, vs_spr
        ld a, (champt)
        or a
        jp nz, win_spr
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
sp_1:   ld ix, f1
        call fighter
        call pump
        ld ix, f2
        call fighter
        call pump
        ld a, (sombra)
        or a
        jr z, sp_3
        ld ix, f1
        call ghost
        ld ix, f2
        call ghost
        call sombras
        ld a, (superf)                  ; the last one is gone
        or a
        jr nz, sp_3
        ld a, (f1 + O_ANIM)
        cp AN_SUPER
        jr z, sp_3
        ld a, (f2 + O_ANIM)
        cp AN_SUPER
        jr z, sp_3
        ld hl, sombra                   ; (but for the pictures already made)
        dec (hl)
        jr nz, sp_3
        ld hl, T_AZUL + 48
        call azul
sp_3:   ld ix, f1
        call shadow
        ld ix, f2
        call shadow
sp_2:   call pump
        ld hl, (satp)                   ; Y = 216: no more
        ld (hl), 216
        inc hl
        ld (hl), 0
        inc hl
        ld (satp), hl
        ret

; ---------------------------------------------------------------- "VS" and the winner
; the row of sprites at HL: 11 bytes, as from wx on
linha:  ld de, wx
        ld bc, 11
        ldir
        push hl
        call place
        pop hl
        ret
; the portrait of the fighter A at HL, 57 or 36 lines down: B; C = colours, mirror
rosto:  ld (wx), hl
        ld l, a
        ld h, 0
        add hl, hl
        ld de, T_ROSTO
        add hl, de
        ld a, (hl)
        ld (wpg), a
        inc hl
        ld a, (hl)
        ld (wpat), a
        ld l, b
        ld h, 0
        ld (wy), hl
        ld a, c
        ld (wat), a
        ld a, 5
        ld (wn), a
        ld a, 16
        ld (wmx), a
        ld hl, 64 * 256 + 0x80          ; 64 lines, 32 and 16: 112, so that the box below has its own
        call ro_1
        ld hl, 32 * 256 + 0x40
        call ro_1
        ld hl, 16 * 256
ro_1:   ld a, l                         ; H lines, L = their size's bits; then the next ones
        ld (wsz), a
        ld a, h
        ld (wmy), a
        push hl
        ld hl, (wx)                     ; (place moves both)
        push hl
        ld a, (wpat)
        push af
        call place
        pop af
        pop hl
        ld (wx), hl
        pop hl
        ld e, h
        ld d, 0
        add a, h
        ld (wpat), a
        ld hl, (wy)
        add hl, de
        ld (wy), hl
        ret
; the name of the fighter A, his middle at C, B lines down
nome:   push bc
        call who_at
        ld de, 4
        add hl, de
        ld de, wpg
        ldi
        ldi
        ld a, (hl)
        ld (wn), a
        pop bc
        add a, a
        add a, a
        add a, a
        neg
        add a, c
        ld l, a
        ld h, 0
        ld (wx), hl
        ld l, b
        ld (wy), hl
        ld a, 16
        ld (wmx), a
        ld (wmy), a
        xor a
        ld (wat), a
        ld (wsz), a
        jp place
vs_spr: ld hl, satbuf                   ; all the 64 sprites are for this
        ld (satp), hl
        ld e, 0                         ; the faces come from the sides
        sub 200
        jr c, vs_1
        ld e, a
        add a, a
        add a, e
        add a, a
        add a, a
        ld e, a
vs_1:   push de
        ld a, (vst)                     ; then the letters, white at first
        cp 198
        jr nc, vs_3
        push af
        ld hl, vs_t
        ld de, wx
        ld bc, 11
        ldir
        pop af
        cp 188
        jr c, vs_2
        ld a, PS_BRANCO
        ld (wat), a
vs_2:   call place
        ld a, (who1)
        ld bc, 148 * 256 + 48
        call nome
        ld a, (who2)
        ld bc, 148 * 256 + 208
        call nome
vs_3:   pop de
        push de
        ld d, 0
        ld hl, 12
        or a
        sbc hl, de
        ld a, (who1)
        ld bc, 36 * 256 + PS_RYU
        call rosto
        pop de
        ld d, 0
        ld hl, 164
        add hl, de
        ld a, (who2)
        ld bc, 36 * 256 + 0x10 + PS_KEN
        call rosto
        jp sp_2
vs_t:   dw 88, 112
        db 5, 16, 64, PS_FOGO, 0x80, G_VS, P_VS
win_spr:
        ld hl, satbuf
        ld (satp), hl
        ld a, (opal)                    ; the band goes from red to white and back, at the blank
        or a
        jr nz, wn_4
        ld a, (frame)
        rrca
        and 31
        cp 16
        jr c, wn_1
        cpl
        and 15
wn_1:   add a, a
        ld h, a
        ld l, a
        ld (faixa + 1), hl
        ld a, 31
        ld (faixa), a
        ld hl, faixa - 3 * (PS_BRANCO * 16 + 1)
        ld (opalp), hl
        ld a, PS_BRANCO * 16 + 1
        ld (opal1), a
        ld a, 1
        ld (opaln), a
        ld (opal), a
wn_4:   ld hl, wn_t
        ld b, 4
wn_3:   push bc
        call linha
        pop bc
        djnz wn_3
        call champion
        ld a, (ix + O_WHO)
        ld hl, 88
        ld bc, 58 * 256 + PS_RYU
        push af
        call rosto
        pop af
        push af
        ld bc, 84 * 256 + 210
        call nome
        ld hl, wn_v
        call linha
        pop af
        add a, a                        ; what he says
        ld b, a
        ld a, (frase)
        add a, b
        add a, a
        ld e, a
        ld d, 0
        ld hl, T_FRASE
        add hl, de
        push hl
        ld hl, wn_f
        ld de, wx
        ld bc, 9
        ldir
        pop hl
        ld de, wpg
        ldi
        ldi
        call place
        ld hl, wn_c                     ; and its box: four lines, a veil
        ld b, 5
wn_2:   push bc
        call linha
        pop bc
        djnz wn_2
        jp sp_2
wn_t:   dw 48, 10                       ; the letters, 48 lines; the band's two ends, a sprite each
        db 10, 16, 32, PS_BRANCO, 0x40, G_WINNER, P_WINNER + 3
        dw 48, 42
        db 10, 16, 16, PS_BRANCO, 0, G_WINNER, P_WINNER + 0x23
        dw 0, 10
        db 1, 48, 46, PS_BRANCO, 0, G_WINNER, P_WINNER
        dw 208, 10
        db 1, 48, 46, PS_BRANCO, 0, G_WINNER, P_WINNER
wn_v:   dw 170, 102
        db 5, 16, 16, 0, 0, G_VENCEU, P_VENCEU
wn_f:   dw 40, 171
        db 11, 16, 32, 0, 0x40
wn_c:   dw 28, 166
        db 1, 200, 1, 0, 0, G_BRANCO, P_BRANCO
        dw 28, 207
        db 1, 200, 1, 0, 0, G_BRANCO, P_BRANCO
        dw 28, 166
        db 1, 1, 42, 0, 0, G_BRANCO, P_BRANCO
        dw 227, 166
        db 1, 1, 42, 0, 0, G_BRANCO, P_BRANCO
        dw 29, 167
        db 1, 198, 40, 0x40, 0, G_PRETO, P_PRETO

; the row of sprites described by wx ... wpat
place:  ld a, (wn)
        or a
        ret z
        add a, a                        ; 64 sprites and no more
        add a, a
        add a, a
        ld hl, (satp)
        add a, l
        ld a, h
        adc a, 0
        cp (satbuf >> 8) + 2
        ret nc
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
        ld a, (ix + O_KIND)
        or a
        ld de, pbuf
        ld a, POSEBANK
        call z, far8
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
        ld a, (mode)                    ; in the menus he may still be on his way
        dec a
        cp 2
        jr nc, fg_0
        ld a, (ix + O_WHO)
        call partof
        jr nz, fg_9
        ld a, (ix + O_WHO)
        ld e, a
        ld d, 0
        ld hl, T_FACE
        add hl, de
        ld a, (hl)                      ; the pages with the poses of the menu
        ld b, 0
        ld hl, lidx
        add hl, bc
        cp (hl)
        jr c, fg_0
        jr nz, fg_9
        call xhe_1
        jr z, fg_0
fg_9:   ld (ix + O_SPOSE), 0xFF
        ret
fg_0:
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
        ld a, (ix + O_BANK)
        add a, (iy + 0)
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
bars:   ld hl, bseen                    ; nothing changed: the usual case
        ld a, (tmr)
        cp (hl)
        jr nz, ba_n
        inc hl
        ld a, (f1 + O_LIFE)
        cp (hl)
        jr nz, ba_n
        inc hl
        ld a, (f2 + O_LIFE)
        cp (hl)
        jr nz, ba_n
        inc hl
        ld a, (f1 + O_GAUGE)
        cp (hl)
        jr nz, ba_n
        inc hl
        ld a, (f2 + O_GAUGE)
        cp (hl)
        jr nz, ba_n
        inc hl
        ld a, (hl)                      ; (a red part that goes, a full gauge)
        or a
        ret z
ba_n:   ld a, (tmr)
        ld (bseen), a
        ld a, (f1 + O_LIFE)
        ld (bseen + 1), a
        ld b, a
        ld a, (f2 + O_LIFE)
        ld (bseen + 2), a
        ld c, a
        ld a, (f1 + O_GAUGE)
        ld (bseen + 3), a
        ld d, a
        ld a, (f2 + O_GAUGE)
        ld (bseen + 4), a
        cp GAUGEMAX
        ld e, 1
        jr nc, ba_m
        ld a, d
        cp GAUGEMAX
        jr nc, ba_m
        ld a, (lag1)
        cp b
        jr nz, ba_m
        ld a, (lag2)
        cp c
        jr nz, ba_m
        dec e
ba_m:   ld a, e
        ld (bseen + 5), a
        ld c, 0
        ld a, (tmr)                     ; the clock
        ld hl, tmrs
        cp (hl)
        jr z, ba_1
        ld (hl), a
        ld c, 0xFF
ba_0:   inc c
        sub 10
        jr nc, ba_0
        add a, 10
        ld de, satbuf + 1 * 8 + 5
        call br_d
        ld a, c
        ld de, satbuf + 0 * 8 + 5
        call br_d
        ld c, 1
ba_1:   ld a, (f1 + O_LIFE)             ; the life shrinks towards the middle, red for a while
        ld hl, lag1
        call br_l
        ld a, d
        ld hl, satbuf + 2 * 8 + 6
        call br_x
        ld a, e
        ld hl, satbuf + 4 * 8 + 6
        call br_x
        ld a, (f2 + O_LIFE)
        ld hl, lag2
        call br_l
        ld a, d
        ld hl, satbuf + 3 * 8 + 6
        call br_s
        ld a, e
        ld hl, satbuf + 5 * 8 + 6
        call br_s
        ld a, (f1 + O_GAUGE)
        ld hl, satbuf + 10 * 8
        ld de, satbuf + 8 * 8 + 5
        call br_g
        ld a, (satbuf + 10 * 8 + 6)     ; on the left it grows from 113 on
        ld b, a
        ld a, 113
        sub b
        ld (satbuf + 10 * 8 + 4), a
        ld hl, satbuf + 12 * 8 + 6
        sub (hl)
        ld (satbuf + 12 * 8 + 4), a
        ld a, (f2 + O_GAUGE)
        ld hl, satbuf + 11 * 8
        ld de, satbuf + 9 * 8 + 5
        call br_g
        ld a, (satbuf + 11 * 8 + 6)
        add a, 143
        ld (satbuf + 13 * 8 + 4), a
        ld a, (wins1)
        ld hl, vit_1
        ld de, satbuf + 6 * 8 + 5
        call br_v
        ld a, (wins2)
        ld hl, vit_2
        ld de, satbuf + 7 * 8 + 5
        call br_v
        ld hl, hudn
        ld a, (hl)
        ld (hl), 0
        or c
        ret z
        ld a, 2                         ; both tables need it
        ld (hudd), a
        ret
; the digit A of the clock to the sprite DE
br_d:   ld l, a
        ld h, 0
        add hl, hl
        push de
        ld de, T_REL
        add hl, de
        pop de
        ld a, (hl)
        ld (de), a
        inc hl
        inc de
        inc de
        ld a, (hl)
        ld (de), a
        ret
; the life A, HL -> its red part -> D, E = dots of both
br_l:   ld b, a
        inc hl
        inc hl
        cp (hl)
        ld (hl), a
        dec hl
        jr z, bv_1
        ld (hl), 40                     ; a blow: the red waits
bv_1:   ld a, (hl)
        or a
        jr z, bv_2
        dec (hl)
        dec hl
        jr bv_3
bv_2:   dec hl
        ld a, (frame)                   ; two dots every four pictures
        and 3
        jr nz, bv_3
        ld a, (hl)
        cp b
        jr z, bv_3
        jr c, bv_3
        dec (hl)
        ld a, (hl)                      ; (not past an empty bar: 1 - 2 = 255, a full one)
        cp b
        jr z, bv_3
        dec (hl)
bv_3:   ld a, (hl)
        cp b
        jr nc, bv_4
        ld a, b
        ld (hl), a
bv_4:   call bl_w
        ld e, a
        ld a, b
        call bl_w
        ld d, a
        ret
bl_w:   push hl
        push de
        ld e, a
        ld d, 0
        ld hl, T_VIDA
        add hl, de
        ld a, (hl)
        pop de
        pop hl
        ret
; the width A of a bar that ends at 113, HL -> its MGX
br_x:   ld b, a
        call br_s
        ld a, 113
        sub b
        dec hl
        dec hl
        ld (hl), a
        ret
; the balls of A rounds won
br_v:   push bc
        add a, a
        ld c, a
        ld b, 0
        add hl, bc
        pop bc
        ld b, (hl)                      ; page, pattern
        inc hl
        ld a, b
        ld (de), a
        inc de
        inc de
        ld a, (de)
        cp (hl)
        ret z
        ld a, (hl)
        ld (de), a
        ld c, 1
        ret
vit_1:  db G_VIT0, P_VIT0, G_VIT1D, P_VIT1D, G_VIT2, P_VIT2
vit_2:  db G_VIT0, P_VIT0, G_VIT1E, P_VIT1E, G_VIT2, P_VIT2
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
; the gauge A: its level to the sprite DE; the levels it has to the sprite HL and what it has of
; the next one two sprites further, a colour each (T_COMP: dots of the first, patterns of both)
br_g:   push hl
        ld c, a
        ld b, 0xFF
bg_1:   inc b
        sub NIVEL
        jr nc, bg_1
        push bc
        ld a, b
        add a, a
        ld l, a
        ld h, 0
        ld bc, T_NIV
        add hl, bc
        ld a, (hl)
        ld (de), a
        inc hl
        inc de
        inc de
        ld a, (hl)
        ld (de), a
        pop bc
        ld a, c                         ; all its dots
        ld l, c
        ld h, 0
        ld de, T_BARRA
        add hl, de
        ld c, (hl)
        ld a, b
        add a, a
        add a, b
        ld l, a
        ld h, 0
        ld de, T_COMP
        add hl, de
        ex de, hl
        pop hl                          ; HL -> the first sprite, DE -> its line of T_COMP, C = dots
        ld a, (de)
        ld b, a
        inc de
        call bg_p
        push de
        ld de, 8 * 2
        add hl, de
        pop de
        inc de
        ld a, c
        sub b
        ld b, a
bg_p:   push hl                         ; B dots, the pattern at DE
        ld a, b
        or a
        ld (hl), 197
        jr nz, bg_q
        ld (hl), 220
bg_q:   push de
        ld de, 6
        add hl, de
        pop de
        ld (hl), b
        inc hl
        ld a, (de)
        cp P_SUPER                      ; three levels: it blinks
        jr nz, bg_r
        ld a, (frame)
        and 8
        ld a, P_SUPER
        jr z, bg_r
        ld a, P_NIVEL2
bg_r:   ld (hl), a
        pop hl
        ld a, 1
        ld (hudn), a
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
        inc hl
        ld c, (hl)
        inc hl
        ld a, (hl)
        and 32                          ; 32 lines: a tall one
        add a, a
        ld (de), a
        inc de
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
        ld (hudf), a
        ld a, 0xFF
        ld (tmrs), a
        ld (bseen), a
        ret
hud0:   db 115, 10, 16, 16, 0, 0, 0             ; the clock
        db 125, 10, 16, 16, 0, 0, 0
        db 28, 15, 1, 8, 0, G_CHEIO, P_CHEIO
        db 143, 15, 1, 8, 0, G_CHEIO, P_CHEIO
        db 28, 15, 1, 8, 0, G_FALTA, P_FALTA
        db 143, 15, 1, 8, 0, G_FALTA, P_FALTA
        db 94, 26, 16, 16, 0, G_VIT0, P_VIT0
        db 146, 26, 16, 16, 0, G_VIT0, P_VIT0
        db 8, 193, 16, 16, 0, 0, 0              ; the levels
        db 232, 193, 16, 16, 0, 0, 0
        db 26, 198, 1, 6, 0, G_FORCA, P_FORCA
        db 143, 198, 1, 6, 0, G_FORCA, P_FORCA
        db 26, 198, 1, 6, 0, G_FORCA, P_FORCA
        db 143, 198, 1, 6, 0, G_FORCA, P_FORCA
        db 112, 2, 16, 32, 0, G_RAIO, P_RAIO    ; from here on nothing changes in a round
        db 128, 2, 16, 32, 0, G_RAIO, P_RAIO + 1
        db 24, 9, 16, 32, 0x10 + PS_RYU, 0, 0   ; the portraits
        db 8, 9, 16, 32, 0x10 + PS_RYU, 0, 0
        db 216, 9, 16, 32, PS_KEN, 0, 0
        db 232, 9, 16, 32, PS_KEN, 0, 0
        db 27, 14, LMAX + 2, 10, 0, G_VAZIO, P_VAZIO
        db 142, 14, LMAX + 2, 10, 0, G_VAZIO, P_VAZIO
        db 8, 15, 62, 21, 0, G_FAIXA, P_FAIXA
        db 186, 15, 62, 21, 0x10, G_FAIXA, P_FAIXA
        db 12, 22, 16, 16, 0, G_VIT0, P_VIT0    ; (the names: hname)
        db 12, 22, 16, 16, 0, G_VIT0, P_VIT0
        db 12, 22, 16, 16, 0, G_VIT0, P_VIT0
        db 12, 22, 16, 16, 0, G_VIT0, P_VIT0
        db 12, 22, 16, 16, 0, G_VIT0, P_VIT0
        db 12, 22, 16, 16, 0, G_VIT0, P_VIT0
        db 12, 22, 16, 16, 0, G_VIT0, P_VIT0
        db 12, 22, 16, 16, 0, G_VIT0, P_VIT0
        db 25, 205, 16, 16, 0, G_LEVEL, P_LEVEL
        db 41, 205, 16, 16, 0, G_LEVEL, P_LEVEL + 1
        db 211, 205, 16, 16, 0, G_LEVEL, P_LEVEL
        db 227, 205, 16, 16, 0, G_LEVEL, P_LEVEL + 1
        db 24, 197, 90, 8, 0, G_FUNDO, P_FUNDO
        db 142, 197, 90, 8, 0, G_FUNDO, P_FUNDO

; "n HITS", "K.O.", "SUPER!"
words:  ld ix, f1
        ld hl, 14
        call hits
        ld ix, f2
        ld hl, 164
        call hits
        ld a, (sfin)
        or a
        ret nz
        ld a, (kot)
        or a
        jr z, wd_1
        ld hl, wd_ko
        ld a, (tover)
        or a
        jr z, wd_2
        ld hl, wd_tp
        dec a
        jr z, wd_2
        ld hl, wd_em
        jr wd_2
wd_1:   ld a, (introt)
        or a
        jr z, wd_4
        cp 51
        ld hl, wd_lu
        jr c, wd_2
        ld a, (round)
        ld hl, wd_r1
        dec a
        jr z, wd_2
        ld hl, wd_r2
        dec a
        jr z, wd_2
        ld hl, wd_r3
        jr wd_2
wd_4:   ret
wd_2:   ld de, wx
        ld bc, 11
        ldir
        jp place
wd_ko:  dw 88, 78
        db 5, 16, 32, 0, 0x40, G_KO, P_KO
wd_tp:  dw 80, 78
        db 6, 16, 32, 0, 0x40, G_TEMPO, P_TEMPO
wd_em:  dw 80, 78
        db 6, 16, 32, 0, 0x40, G_EMPATE, P_EMPATE
wd_r1:  dw 80, 78
        db 6, 16, 32, 0, 0x40, G_ROUND1, P_ROUND1
wd_r2:  dw 80, 78
        db 6, 16, 32, 0, 0x40, G_ROUND2, P_ROUND2
wd_r3:  dw 80, 78
        db 6, 16, 32, 0, 0x40, G_ROUND3, P_ROUND3
wd_lu:  dw 88, 78
        db 5, 16, 32, 0, 0x40, G_LUTE, P_LUTE
hits:   ld a, (ix + O_CTIME)
        or a
        ret z
        ld (wx), hl
        ld hl, 58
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
        ld a, (sfin)                    ; no bars: the rest takes their place
        ld hl, vst
        or (hl)
        ld hl, champt
        or (hl)
        jr z, at_0
        ld a, (satb)
        ld b, 28
        call wregi
        ld a, 8
        ld b, 14
        call wregi
        ld de, satbuf + HUDB
        ld a, (sfin)
        or a
        jr nz, at_8
        ld de, satbuf
at_8:   ld hl, (satp)
        or a
        sbc hl, de
        ex de, hl
        ld a, (hid)
        rlca
        or 0x40
        ld b, a
        xor a
        jr at_7
at_0:
        ld a, (satb)
        ld b, 28
        call wregi
        ld a, 8
        ld b, 14
        call wregi
        ld hl, hudf
        ld a, (hl)
        or a
        jr z, at_1
        dec (hl)
        ld hl, satbuf
        jr at_3
at_1:   ld hl, hudd
        ld a, (hl)
        or a
        jr z, at_2
        dec (hl)
        ld hl, satbuf
        ld de, NDYN * 8
        call at_4
at_2:   ld hl, satbuf + HUDB            ; what follows the bars
at_3:   ex de, hl
        ld hl, (satp)
        or a
        sbc hl, de
        ex de, hl
; DE bytes at HL, which is in satbuf, to their place
at_4:   ld a, (hid)
        rlca
        or 0x40
        add a, h
        sub satbuf >> 8
        ld b, a
        ld a, l
at_7:   di
        out (VDP_CTRL), a
        ld a, b
        out (VDP_CTRL), a
        ei
        ld b, e
        ld c, VDP_DATA
        inc b
        dec b
        jr z, at_6
at_5:   otir
at_6:   ld a, d
        or a
        ret z
        dec d
        jr at_5

; ---------------------------------------------------------------- sound
; A = effect (1 ...), on the next of the three channels
sfx:    or a
        ret z
        push hl
        ld hl, mute
        bit 0, (hl)
        pop hl
        ret nz
        push hl
        push de
        push bc
        dec a
        if OPL
        ld e, a
        ld d, 0
        ld a, (opl)                     ; a real one?
        or a
        jr z, sf_0
        ld hl, T_SMPFX
        add hl, de
        ld a, (hl)
        ld hl, wtop
        cp (hl)
        jr nc, sf_0
        ld d, 20                        ; (lower than the voices)
        call sample
        pop bc
        pop de
        pop hl
        ret
sf_0:   ld a, e
        endif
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
; the shout of the fighter IX for the animation A
voice:
        if OPL
        ld e, a
        ld a, (demo)
        or a
        ret nz
        ld d, 0
        ld a, (opl)
        or a
        jr z, vo_p
        ld hl, T_VOZ
        add hl, de
        ld a, (ix + O_WHO)
        or a
        jr z, vo_1
        ld de, NANIMS
vo_3:   add hl, de
        dec a
        jr nz, vo_3
vo_1:   ld a, (hl)
        ld hl, wtop
        cp (hl)
        ret nc
        ld d, 10
        jp sample
vo_p:   ld a, e                         ; the PSG: the Super and the defeat
        ld b, 1
        cp AN_SUPER
        jr z, vo_2
        inc b
        cp AN_DERROTA
        ret nz
vo_2:   ld a, (ix + O_WHO)
        cp 2
        ret nc
        add a, a
        add a, b
        ld (pcmreq), a
        endif
        ret

        if NAR
; the announcer: A = 0 "round" 1-3 the number 4 "fight" 5 "K.O." 6 "you" 7 "win" 8 "lose"
; Z: by the PSG (the picture stands still, the next word need not wait)
say:    ld e, a
        ld d, 0
        ld a, (opl)
        or a
        ld a, e
        jr z, sy_1
        ld hl, T_NAR
        add hl, de
        ld a, (hl)
        ld hl, wtop
        cp (hl)
        jr nc, sy_2
        ld d, 4
        call sample
sy_2:   or 1
        ret
sy_1:   add a, 5
        ld (pcmreq), a
        cp a
        ret
        endif

        if OPL
; ---------------------------------------------------------------- OPL4
; wave register C = A
wave:   push af
        ld a, c
        out (0x7E), a
        pop af
        out (0x7F), a
        ret
; the sample A on the next voice, D = attenuation; it starts with the next picture
; (the chip needs 0.3 ms to read the header)
sample: ld e, a
        if SEQ
        ld a, (vrdy)                    ; not all of them are there yet: silence
        cp 2
        ret nz
        else
        ld a, (oleft)
        ld hl, oleft + 1
        or (hl)
        ret nz
        endif
        ld a, (vslot)
        inc a
        cp 8
        jr c, sm_1
        ld a, 1
sm_1:   ld (vslot), a
        ld b, a
        add a, 0x68                     ; key off
        ld c, a
        xor a
        call wave
        ld a, b
        add a, 0x20
        ld c, a
        ld a, (sfnlo)
        call wave
        ld a, b
        add a, 0x08
        ld c, a
        ld a, e
        add a, 0x80                     ; waves 384 on: the headers in RAM
        call wave
        ld a, b
        add a, 0x38
        ld c, a
        ld a, (sfnhi)
        call wave
        ld a, b
        add a, 0x50
        ld c, a
        ld a, d
        add a, a
        inc a
        call wave
        ld a, 1
sm_2:   add a, a
        djnz sm_2
        ld hl, vkon
        or (hl)
        ld (hl), a
        ret
; once a picture: starts what waits, feeds the music
opl_run:
        ld a, (opl)
        or a
        jp z, pcm
        ld hl, vkon
        ld e, (hl)
        ld (hl), 0
        ld c, 0x68
or_1:   srl e
        jr nc, or_2
        ld a, 0x80
        call wave
or_2:   inc c
        ld a, e
        or a
        jr nz, or_1
        if SEQ
        call qrun
        endif
        ld a, (mticks)                  ; the ring holds 69 blocks ahead: when
        cp 40                           ; half of them are gone, no more waiting
        ret c
        ld b, 4
or_3:   push bc
        call feed
        pop bc
        djnz or_3
        ret

; 114 bytes of music to the ring, a quarter of a block, if one is due
feed:   ld a, (mrem)
        or a
        jr nz, fe_2
        ld a, (mon)
        or a
        ret z
        xor a
        ld hl, mticks
        or (hl)
        ret z
        dec (hl)
        ld a, 4
        ld (mrem), a
        call fopen
        jr fe_3
; the next block of the ring: its address
fopen:  ld c, 2
        ld a, 0x11
        call wave
        inc c
        ld a, 0x20
        call wave
        inc c
        ld hl, (maddr)
        ld a, h
        call wave
        inc c
        ld a, l
        call wave
        ld de, 456
        add hl, de
        ld a, (mslot)
        inc a
        cp NRING
        jr c, fe_1
        xor a
        ld hl, RINGLO
fe_1:   ld (mslot), a
        ld (maddr), hl
        ld a, 6
        out (0x7E), a
        ret
fe_2:   ld c, 2                         ; the CPU at the sample memory
        ld a, 0x11
        call wave
fe_3:   ld a, 6
        out (0x7E), a
        ld a, (mbank)
        ld (0x7000), a
        ld hl, (mptr)
        ld c, 0x7F
        call o114
        ld (mptr), hl
        ld a, 1
        ld (0x7000), a
        ld c, 2
        ld a, 0x10
        call wave
        ld hl, mrem
        dec (hl)
        ret nz
fclose: ld hl, mcnt
        dec (hl)
        jr nz, or_5
        ld (hl), 35
        ld hl, mbank
        inc (hl)
        ld hl, 0x8000
        ld (mptr), hl
or_5:   ld hl, (mleft)
        dec hl
        ld (mleft), hl
        ld a, h
        or l
        ret nz
        ld hl, mloop
        ld de, mbank
        ld bc, 6
        ldir
        ret

opl_init:
        if SEQ
        xor a
        ld (mqon), a
        ld (mqth), a
        ld (vrdy), a
        ld (obig), a
        ld h, a
        ld l, a
        ld (oseg), hl
        ld (opend), hl
        endif
        ld a, 5                         ; NEW, NEW2
        out (0xC6), a
        ld a, 3
        out (0xC7), a
        ld a, 2
        out (0x7E), a
        ex (sp), hl
        ex (sp), hl
        in a, (0x7F)
        and 0xE0
        cp 0x20                         ; the OPL4's number
        ret nz
        ld c, 2
        ld a, 0x11
        call wave
        if SEQ
        ld e, 0x07                      ; 508 KB
        ld a, 0x77
        call oi_w
        endif
        ld e, 0x05                      ; 200000h + 380 KB, 252 KB, 124 KB
        ld a, 0x33                      ; (where there is less, they are the same place)
        call oi_w
        ld e, 0x03
        ld a, 0x55
        call oi_w
        ld e, 0x01
        ld a, 0xAA
        call oi_w
        ld e, 0x01
        call oi_r
        cp 0xAA
        ret nz                          ; no sample memory
        xor a
        ld (onow), a
        ld hl, SFNHIB * 256 + SFNLOB
        ld (sfnlo), hl
        ld a, IMGBANKB
        ld (obk), a
        ld hl, OLEFTB
        ld (oleft), hl
        ld e, 0x03
        call oi_r2
        cp 0x55
        ld a, NWAVE128 + 1              ; 128 KB: only the first samples
        ld hl, OLEFT128
        jr nz, oi_0
        ld e, 0x05
        call oi_r2
        cp 0x33
        ld a, NWAVE + 1
        jr nz, oi_1
        ld hl, SFNHI * 256 + SFNLO      ; room for the better ones
        ld (sfnlo), hl
        ld a, IMGBANK
        ld (obk), a
        ld a, NWAVE + 1
        ld hl, OLEFT
oi_0:   ld (oleft), hl
oi_1:   ld (wtop), a
        if SEQ
        ld e, 0x07
        call oi_r2
        cp 0x77
        jr nz, oi_2
        ld a, 1
        ld (obig), a
oi_2:
        endif
        ; the memory, from 200000h: headers, ring, samples; loaded by OLOAD, the ring by MSTART
        ld hl, 0x8000
        ld (oadr), hl
        ld a, 0x20
        ld (owav), a
        ld c, 2
        ld a, 0x10
        call wave
        ld c, 0xF9                      ; the waves at full level
        xor a
        call wave
        call oload                      ; the headers: the chip reads one when it is told the wave
        call oload
        call oload
        if SEQ
        ld a, (obig)                    ; 512 KB: first what all songs share and the menus' one, then the voices
        or a
        jr z, oi_5
        ld hl, oleft
        ld de, oimg
        ld bc, 8
        ldir
        ld hl, T_COMUM
        ld (oseg), hl
        if SELE
        ld a, NWHO
        call th_at
        ld de, mqst
        ld bc, 6
        ldir
        ld a, NWHO + 1
        ld (mqth), a
        endif
        ld hl, 0
        ld (oleft), hl
oi_5:
        endif
        ; voice 0: the ring, 22050 Hz
        ld c, 0x20
        ld a, 1
        call wave
        ld c, 0x08
        ld a, 0x80
        call wave
        ld b, 0
oi_4:   djnz oi_4
        ld c, 0x38
        xor a
        call wave
        ld c, 0x50
        ld a, 6 * 2 + 1                 ; steps of 0.375 dB down
        call wave
        ; timer 2: 64 steps = 456 samples of the music
        ld a, 3
        out (0xC4), a
        ld a, 256 - 64
        out (0xC5), a
        ld a, 4
        out (0xC4), a
        ld a, 0x80
        out (0xC5), a
        ld a, 4
        out (0xC4), a
        ld a, 0x62                      ; timer 2 on, both masked (see tick)
        out (0xC5), a
        ld a, 1
        ld (opl), a
        ret
; A to / from 200000h + E * 64 KB + F000h
oi_a:   push af
        ld c, 3
        ld a, 0x20
        add a, e
        call wave
        inc c
        ld a, 0xF0
        call wave
        inc c
        xor a
        call wave
        inc c
        pop af
        ret
oi_w:   call oi_a
        jp wave
oi_r2:  push bc
        call oi_r
        pop bc
        ret
oi_r:   call oi_a
        ld a, 6
        out (0x7E), a
        ex (sp), hl
        ex (sp), hl
        in a, (0x7F)
        ret

; no OPL4: a digitised voice on the PSG's volume, while the picture stands
pcm:    ld a, (pcmreq)
        or a
        ret z
        ld b, a
        xor a
        ld (pcmreq), a
        ld a, b
        dec a
        add a, a
        add a, a
        ld e, a
        ld d, 0
        ld hl, T_PCM
        add hl, de
        ld e, (hl)
        inc hl
        ld d, (hl)                      ; DE = place in the banks
        inc hl
        ld c, (hl)
        inc hl
        ld b, (hl)                      ; BC = bytes, two samples each
        ld a, b
        or c
        ret z
        ld a, d
        rlca
        rlca
        and 3
        add a, PCMBANK
        ld (mbank), a
        ld (0x7000), a
        ld a, d
        and 0x3F
        or 0x80
        ld d, a
        ld a, 7                         ; no tone, no noise: only the level
        out (0xA0), a
        ld a, 0xBF
        out (0xA1), a
        ld a, 8
        out (0xA0), a
pc_n1:  ld a, (de)
        ld h, a
        rrca
        rrca
        rrca
        rrca
        and 15
        out (0xA1), a
        ld a, (isrf)                    ; an interrupt took its time: wait less
        or a
        ld a, (pcmw)                    ; 471 cycles a sample at 3.58 MHz: 7600 Hz
        jr z, pc_n2
        xor a
        ld (isrf), a
        ld a, (pcmwi)
pc_n2:  dec a
        jr nz, pc_n2
        ld a, h
        and 15
        out (0xA1), a
        ld a, (pcmn)
pc_n3:  dec a
        jr nz, pc_n3
        inc de
        bit 6, d
        jr z, pc_n4
        ld d, 0x80
        ld a, (mbank)
        inc a
        ld (mbank), a
        ld (0x7000), a
pc_n4:  dec bc
        ld a, b
        or c
        jr nz, pc_n1
        ld a, 1
        ld (0x7000), a
        ret
        endif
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

; ---------------------------------------------------------------- the menus
; to the mode (modereq) - 1, in the dark
change: cp 4                            ; a fight: what it needs loads before the screen goes dark
        jr nz, cg_9
        ld a, (demo)
        cp 2
        call nz, ps_1
        ld a, 4
cg_9:   dec a
        ld (mode), a
        ld a, (demo)                    ; the opening ends in the title's own picture
        cp 3
        jr z, cg_0
        ld a, 0x20
        ld b, 1
        call wregi
        ld a, 3
        ld (blank), a
cg_0:   xor a
        ld (adiant), a
        ld (mdyn), a
        ld (modereq), a
        ld (paused), a
        ld (conf1), a
        ld (conf2), a
        ld (mtimer), a
        ld (superf), a
        ld (champt), a
        ld (kot), a
        ld (introt), a
        ld (stopt), a
        dec a
        ld (prevd1), a                  ; what is held now does not count
        ld (prevd2), a
        ld a, (mode)
        cp 4
        ret z                           ; the scenes bring their own colours
        call parts
        ld a, 2
        ld (satb), a
        xor a                           ; the 96 colours of bars, lights, clothes
        call pal_at
        ld hl, T_PAL
        ld bc, VDP_PAL
        otir
        ld b, 32
        otir
        ld a, (mode)                    ; 160 colours: the menu's, or the stage's
        cp 3
        jr nz, cg_1
        ld a, (stage)
        add a, STAGEBANK
        ld (0x7000), a
        ld hl, 0x8020
        jr cg_3
cg_1:   ld hl, 0x8000
        ld de, 480
        push af
        ld a, MENUBANK
        ld (0x7000), a
        pop af
        or a
        jr z, cg_3
        ld b, a
        ld a, (arc)                     ; (the ladder's map has the choice's colours)
        or a
        jr z, cg_2
        ld b, 1
cg_2:   add hl, de
        djnz cg_2
cg_3:   ld a, 96
        call pal_at
        ld bc, 224 * 256 + VDP_PAL      ; 224 + 256
        otir
        otir
        ld a, 1
        ld (0x7000), a
        ld a, (mode)
        cp 3
        jp z, newmatch
        ld b, a
        xor a
        ld (cam), a
        ld (camn), a
        ld a, b
        or a
        jp nz, cg_4
        ld (arc), a
        ld a, 1                         ; title: the computer plays Ken again
        ld (aion), a
        ld hl, 0x0100
        ld (who1), hl
        ret
resto:  call place4
        ld a, c
        jp need
; what the new mode needs from the ROM, and its music
parts:  ld a, (demo)
        cp 2
        call nz, two
        ld a, (mode)
        cp 3
        jr z, ps_1
        push af
        ld a, 10
        call need
        pop af
        or a
        jr z, ps_0
        push af
        ld a, 12                        ; the portraits
        call need
        pop af
        cp 2
        call z, hurry
        ld b, 8                         ; the fighters; the Super's background can wait
        ld a, 1
        call needb
        jr ps_3
ps_1:   ld a, (demo)
        cp 2
        call nz, two
        call arena
        ld a, (demo)
        cp 2
        ret z
ps_2:   ld a, 1                         ; bars, fighters
        call need
        ld a, 12                        ; faces and letters of "VS" and "WINNER"
        call need
        ld a, (who1)                    ; those two, all of them
        call resto
        ld a, (who2)
        call resto
        if OPL
        call needopl
        if SEQ
        ld a, (obig)                    ; the menus' song goes on until the "VS" (NEWMATCH)
        or a
        ret nz
        endif
        endif
ps_3:
        if OPL
        if SELE
        ld a, (obig)                    ; (QMENU starts it)
        or a
        ret nz
        endif
        ld a, (mcur)
        cp 1
        ret z
        xor a
        call mstart
        call mgo
        endif
        ret
ps_0:   ld (demo), a
        ld h, a
        ld l, a
        ld (didle), hl
        ret
cg_4:   dec a
        jr z, cg_5
        ld a, (arc)                     ; the stage: chosen, or the ladder's
        or a
        ret z
cg_5:
        ld hl, objs                     ; the fighters, at their marks
        ld de, f1
        ld bc, 7 * OSIZE
        ldir
        ld hl, 44
        ld (f1 + O_X), hl
        ld hl, 212
        ld (f2 + O_X), hl
        call dress
        jp fa_2
; VDP palette from the colour A on
pal_at: ld b, 16
        call wregi
        ret
; f1 and f2 become who1 and who2: tables, colours, fireballs
dress:  ld ix, f1
        ld iy, s1
        ld a, (who1)
        ld c, a
        ld b, 0
        call dr_1
        ld a, PS_RYU * 16
        call dr_c
        ld ix, f2
        ld iy, s2
        ld a, (who1)
        ld b, a
        ld a, (who2)
        ld c, a
        cp b                            ; the same one twice: other clothes
        ld b, 1
        jr z, dr_2b
        dec b
dr_2b:
        call dr_1
        ld a, PS_KEN * 16
dr_c:   push af                         ; colours: T_COR + 48 * (2 * C + B)
        ld a, (wclo)
        or a
        jr z, dr_5
        pop af
        ret
dr_5:
        ld a, c
        add a, a
        add a, b
        ld hl, T_COR
        ld de, 48
        jr z, dr_3
        ld b, a
dr_2:   add hl, de
        djnz dr_2
dr_3:   pop af
        call pal_at
        ld bc, 48 * 256 + VDP_PAL
        otir
        ret
dr_1:   ld (ix + O_WHO), c
        ld (ix + O_SPOSE), 0xFF
        push bc
        ld a, c
        call who_at
        ld a, (hl)
        ld (ix + O_POSES), a
        inc hl
        ld a, (hl)
        ld (ix + O_POSES + 1), a
        inc hl
        ld a, (hl)
        ld (ix + O_ANIMS), a
        inc hl
        ld a, (hl)
        ld (ix + O_ANIMS + 1), a
        ld bc, 8
        add hl, bc
        ld a, (hl)
        ld (iy + O_PAL), a
        pop bc
        push bc
        ld a, c
        call place4                     ; he comes, if he is not here
        ld a, c
        call cbank
        ld (ix + O_BANK), a
        pop bc
        ret
; HL -> T_WHO's entry of the fighter A
who_at: add a, a
        add a, a
        add a, a
        add a, a
        ld l, a
        ld h, 0
        ld de, T_WHO
        add hl, de
        ret
; the face of the fighter A in two of them, DE -> the first one's page
hface:  add a, a
        ld l, a
        ld h, 0
        push de
        ld de, T_CARA
        add hl, de
        pop de
        ld b, (hl)
        inc hl
        ld c, (hl)
        ex de, hl
        ld de, 6
        ld (hl), b
        inc hl
        inc hl
        ld (hl), c
        add hl, de
        ld (hl), b
        inc hl
        inc hl
        inc c
        ld (hl), c
        ret
; the name of the fighter A in four HUD sprites, DE -> the first one's Y; C = 0 on the left, 1 on the right
hname:  push de
        call who_at
        pop de
        inc hl
        inc hl
        inc hl
        inc hl
        ld a, (hl)
        ld (rpg), a
        inc hl
        ld a, (hl)
        ld (rpt), a
        inc hl
        ld b, (hl)                      ; sprites it needs
        dec c
        ld c, 8
        jr nz, hn_1
        ld a, b                         ; on the right it ends at 248
        add a, a
        add a, a
        add a, a
        add a, a
        neg
        add a, 248
        ld c, a
hn_1:   ex de, hl
        ld d, 4
hn_2:   ld a, b
        or a
        ld a, 40
        jr nz, hn_3
        ld a, 220                       ; not this one
        inc b
hn_3:   dec b
        ld (hl), a
        inc hl
        inc hl
        inc hl
        inc hl
        ld (hl), c
        ld a, c
        add a, 16
        ld c, a
        inc hl
        ld a, (rpg)
        ld (hl), a
        inc hl
        inc hl
        ld a, (rpt)
        ld (hl), a
        inc a
        ld (rpt), a
        inc hl
        dec d
        jr nz, hn_2
        ret

menu:   ld hl, mtimer
        inc (hl)
        ld a, (pads)                    ; directions just pressed
        ld hl, prevd1
        call edge
        ld (newd1), a
        ld a, (pads + 4)
        ld hl, prevd2
        call edge
        ld (newd2), a
        ld a, (syshit)                  ; space: a blow of the first player
        and 1
        ld hl, pads + 2
        or (hl)
        ld (hl), a
        ld a, (blank)
        or a
        ret nz
        ld a, (mode)
        or a
        jr nz, me_1
        ld a, (pads + 2)                ; title
        ld hl, pads + 6
        or (hl)
        if ABERT
        jp z, idle
        else
        ret z
        endif
        ld a, 2
        jp go
me_1:   ld a, (mdyn)
        or a
        jp nz, fa_0
        ld a, (newd1)                   ; stage
        ld hl, newd2
        or (hl)
        ld c, a
        ld a, c
        and 15
        jr z, me_9
        ld a, (stage)
        bit 0, c
        jr z, me_2
        dec a
me_2:   bit 1, c
        jr z, me_3
        inc a
me_3:   bit 2, c
        jr z, me_5
        sub 4
me_5:   bit 3, c
        jr z, me_6
        add a, 4
me_6:   bit 7, a
        jr z, me_7
        add a, NSTAGE
me_7:   cp NSTAGE
        jr c, me_4
        sub NSTAGE
me_4:   ld (stage), a
        call hurry
        ld a, SN_GOLPE
        call sfx
me_9:
        ld a, (pads + 2)
        ld hl, pads + 6
        or (hl)
        ret z
        ld a, 4
go:     ld (modereq), a
        ld a, SN_ACERTO_FORTE
        jp sfx
; DE -> who: chosen
ch_ok:  inc de
        inc de
        inc de
        ld a, 1
        ld (de), a
        ld a, 75
        ld (mdelay), a
        ld a, SN_ACERTO
        call sfx
        ld a, AN_VITORIA
        jp start
; A = directions, (HL) those of the last picture -> A = the new ones
edge:   ld c, a
        ld a, (hl)
        ld (hl), c
        cpl
        and c
        ret

msprites:
        ld a, 2                         ; the whole table, every time
        ld (hudf), a
        ld hl, satbuf
        ld (satp), hl
        ld a, (mode)
        or a
        jr nz, ms_1
        ld a, (mtimer)                  ; title
        and 32
        ld hl, wd_ap
        call z, wd_2
        jp sp_2
ms_1:   ld a, (mdyn)
        or a
        jp nz, fa_1
        ld a, (stage)                   ; stage: the frame blinks
        ld hl, ms_t
        call box
        ld hl, G_BRANCO * 256 + P_BRANCO
        ld a, (mtimer)
        and 8
        jr z, ms_2
        ld hl, G_AMAR * 256 + P_AMAR
ms_2:   ld a, 3
        call frame4
        jp sp_2
ms_t:   db AX1, AY1, AW1, AH1, AX2, AY2, AW2, AH2, AX3, AY3, AW3, AH3, AX4, AY4, AW4, AH4
        db AX5, AY5, AW5, AH5, AX6, AY6, AW6, AH6, AX7, AY7, AW7, AH7, AX8, AY8, AW8, AH8
; the box A of the table HL -> B C D E = x y w h
box:    add a, a
        add a, a
        ld e, a
        ld d, 0
        add hl, de
        ld b, (hl)
        inc hl
        ld c, (hl)
        inc hl
        ld d, (hl)
        inc hl
        ld e, (hl)
        ret
; four bars, A dots thick, around B C D E; HL = page, pattern of the colour
frame4: ld (rth), a
        ld a, h
        ld (rpg), a
        ld a, l
        ld (rpt), a
        push de
        ld a, (rth)
        ld e, a
        call bar                        ; top
        pop de
        push bc
        push de
        ld a, (rth)
        ld l, a
        ld a, c
        add a, e
        sub l
        ld c, a
        ld e, l
        call bar                        ; bottom
        pop de
        pop bc
        push de
        ld a, (rth)
        ld d, a
        call bar                        ; left
        pop de
        ld a, (rth)
        ld l, a
        ld a, b
        add a, d
        sub l
        ld b, a
        ld d, l
; one sprite of plain colour: B C = x y, D E = width, height
bar:    ld hl, (satp)
        ld a, c
        dec a
        ld (hl), a
        inc hl
        ld (hl), 0
        inc hl
        ld (hl), e
        inc hl
        ld (hl), 0
        inc hl
        ld (hl), b
        inc hl
        ld a, (rpg)
        ld (hl), a
        inc hl
        ld (hl), d
        inc hl
        ld a, (rpt)
        ld (hl), a
        inc hl
        ld (satp), hl
        ret
wd_ap:  dw 64, TITY
        db 8, 16, 16, 0, 0, G_APERTE, P_APERTE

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
        ld a, (ix + O_KIND)
        or a
        ret nz
        ld de, hbuf
        ld a, ANIMBANK
; HL -> 8 bytes of the bank A, by way of the place DE (f2's is 32 on), which keeps the last ones. BC goes through
far8:   push af
        db 0xDD, 0x7D                   ; LD A, IXL
        cp f2 & 0xFF
        jr nz, fr_0
        ld a, e
        add a, 32
        ld e, a
fr_0:   ld a, (de)
        cp l
        jr nz, fr_1
        inc e
        ld a, (de)
        cp h
        jr nz, fr_2
        inc e
        ex de, hl
        pop af
        ret
fr_2:   dec e
fr_1:   pop af
        push bc
        ld (0x7000), a
        ex de, hl
        ld (hl), e
        inc l
        ld (hl), d
        inc l
        ex de, hl
        push de
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        pop hl
        ld a, 1
        ld (0x7000), a
        pop bc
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
        ld a, (ix + O_KIND)
        or a
        jr z, sp_f
        ld de, T_STEP
        add hl, de
        ret
sp_f:   ld de, T_STEPF
        add hl, de
        ld de, sbuf
        ld a, ANIMBANK
        jr far8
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
        ld a, (ix + O_ANIM)
        call voice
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
        db 0, SN_GANCHO, SN_GIRO, 0, 0, 0, 0, SN_CARGA, 0, 0, 0, 0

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
av_2:   ld a, (superf)                  ; a Super's opening: on the spot
        or a
        jr nz, av_1
        call anim_ptr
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
event:  ld b, 0
        cp 7
        jr nz, ev_1
        inc b
ev_1:   ld c, a
        ld a, b
        ld (hlow), a
        ld a, c
        dec a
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
        db 58, AN_QUEDA, 9, 8, SN_ACERTO_FORTE, 0       ; baixo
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
        ld de, 10
        ld b, 5
        jr fi_0
fire:   ld iy, (shot)
        ld a, (iy + O_ON)
        or a
        ret nz
        ld de, 9
        ld b, 1
fi_0:   push de                         ; each one has his own
        ld a, (ix + O_WHO)
        call who_at
        pop de
        add hl, de
        ld c, (hl)
        ld iy, (shot)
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

; IX hits IY: hdmg, hanim, hstop, hsnd, hlow
hurt:   ld a, (iy + O_BACK)             ; does he guard?
        or a
        jp z, hu_0
        ld a, (iy + O_ANIM)
        ld c, AN_BLOQUEIO
        cp AN_DEFESA
        jr z, hu_g
        cp AN_BLOQUEIO
        jr z, hu_g
        ld c, AN_BLOQUEIO_BAIXO
        cp AN_DEFESA_BAIXA
        jr z, hu_h
        cp AN_BLOQUEIO_BAIXO
        jr z, hu_h
        cp AN_ABAIXAR
        jr z, hu_h
        ld c, AN_BLOQUEIO
        cp AN_LEVANTAR
        jr c, hu_g
        jr hu_0
hu_g:   ld a, (hlow)                    ; standing: the sweep gets through
        or a
        jr nz, hu_0
hu_h:   ld a, (hdmg)                    ; a guarded special still takes a little
        cp 10
        ld b, 0
        jr c, hu_i
        ld b, 2
hu_i:   ld a, (iy + O_LIFE)
        sub b
        jr z, hu_0
        jr c, hu_0
        ld (iy + O_LIFE), a
        ld a, (iy + O_GAUGE)
        add a, 2
        cp GAUGEMAX
        jr c, hu_j
        ld a, GAUGEMAX
hu_j:   ld (iy + O_GAUGE), a
        ld (ix + O_HITOK), 1
        ld a, 3
        ld (stopt), a
        ld a, SN_DEFESA
        call sfx
        push ix
        push iy
        pop ix
        ld a, c
        call start0
        pop ix
        ret
hu_0:   ld a, (iy + O_ANIM)             ; still reeling: one more in a row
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
        ld a, (sombra)                  ; (the white is blue now)
        or a
        jr nz, hu_x
        ld (iy + O_FLASH), 5
hu_x:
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
        ld hl, wins2                    ; the round is the other one's
        ld de, f2 + O_ANIM
        ld a, (ix + O_ME)
        or a
        jr z, hu_w
        dec hl
        ld de, f1 + O_ANIM
hu_w:   inc (hl)
        ld a, (de)
        cp AN_SUPER
        call z, rays
        ld a, 24
        ld (stopt), a
        ld a, SN_KO
        call sfx
        ld a, AN_DERROTA
        jr hu_7
hu_6:   ld (ix + O_LIFE), a
        ld a, (hanim)
hu_7:   push af
        call start0
        pop af
        call voice
        pop ix
        ret

; ---------------------------------------------------------------- the fight
again:  ld a, (arc)
        or a
        jp nz, fa_3
        inc a                           ; the match is over: other fighters?
        ld (champt), a
        inc a
        ld (modereq), a
        ret
newmatch:
        ld a, (demo)
        or a
        ld a, 0
        jr nz, nm_1
        ld a, 210
nm_1:   ld (vst), a
        if SEQ
        ld hl, 0
        or a
        jr z, nm_2
        ld a, (obig)
        or a
        jr z, nm_2
        if VSM
        ld hl, T_VSM
        ld a, 5
        call qgo
        else
        call moff
        ld a, 5
        ld (mcur), a
        endif
        ld a, (who2)                    ; and the fight's one loads
        call theme
        ld hl, 1 + VSM * 311
nm_2:   ld (vmus), hl
        ld a, (bcount)
        ld (vmub), a
        endif
        ld hl, 0
        ld (wins1), hl
        ld a, h
        ld (f1 + O_GAUGE), a
        ld (f2 + O_GAUGE), a
        ld a, 1
        ld (round), a
        xor a                           ; the stage's first picture, in its two places
        ld (farn), a
        ld a, (strate)
        ld (fart), a
        ld a, (stkind)
        or a
        jr z, reset
        ld a, (stseg)
        ld c, a
        call whole
        jr nz, reset
        call patch0
        call patch0
reset:  ld a, (f1 + O_GAUGE)            ; the gauges go on from round to round
        push af
        ld a, (f2 + O_GAUGE)
        push af
        ld hl, objs
        ld de, f1
        ld bc, 7 * OSIZE
        ldir
        pop af
        ld (f2 + O_GAUGE), a
        pop af
        ld (f1 + O_GAUGE), a
        call dress
        call placar
        jr re_1
; the bars' sprites, with their names and faces
placar: call hudinit
        ld a, (who1)
        ld de, satbuf + 24 * 8
        ld c, 0
        call hname
        ld a, (who2)
        ld de, satbuf + 28 * 8
        ld c, 1
        call hname
        ld a, (who1)
        ld de, satbuf + 16 * 8 + 5
        call hface
        ld a, (who2)
        ld de, satbuf + 18 * 8 + 5
        jp hface
re_1:
        ld a, 99
        ld (tmr), a
        ld a, TEMPO
        ld (tmrc), a
        ld hl, LIFEMAX                  ; (and no wait)
        ld (lag1), hl
        ld (lag2), hl
        ld a, l
        ld (lag1 + 2), a
        ld (lag2 + 2), a
        call raysoff
        xor a
        ld (tover), a
        ld hl, (stx1)
        ld (f1 + O_X), hl
        ld hl, (stx2)
        ld (f2 + O_X), hl
        ld a, (stcam)
        srl a
        ld (cam), a
        ld (camn), a
        ld a, 0xFF
        ld (places + 1), a
        ld (places + 3), a
        xor a
        ld (kot), a
        ld (superf), a
        ld (snst), a
        ld (stopt), a
        ld (aipos), a
        ld (aiguard), a
        ld (champt), a
        ld a, 115 + NAR * 35
        ld (aitime), a
        ld a, 110 + NAR * 35                       ; "ROUND n", then "LUTE!"
        ld (introt), a
        ld a, (vst)
        or a
        ret z
        ld a, (who1)                    ; "VS": both faces, the stage in the dark
        ld c, PS_RYU * 16
        call rostop
        ld a, (who2)
        ld c, PS_KEN * 16
        call rostop
        ld hl, T_VSP
        call fogo
        ld de, 0xBE00 - 288
        jp stpal
fogo:   ld a, PS_FOGO * 16              ; the 16 colours at HL for the fire's set
        jr ro_p
; the colours of the portrait of the fighter A, from the colour C on
rostop: ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ld d, h
        ld e, l
        add hl, hl
        add hl, de
        ld de, T_ROSTOP
        add hl, de
        ld a, c
ro_p:   call pal_at
        ld bc, 48 * 256 + VDP_PAL
        otir
        ret
; the "VS" is over: a blow, after a while, or its time
vslog:  dec a
        ld (vst), a
        jr z, vl_1
        cp 160
        ret nc
        ld a, (pads + 2)
        ld hl, pads + 6
        or (hl)
        ret z
        if SEQ
        ld hl, (vmus)                   ; so the song too
        ld a, h
        or l
        jr z, vl_1
        ld hl, 1
        ld (vmus), hl
        endif
vl_1:   xor a
        ld (vst), a
        ld hl, T_PAL + PS_FOGO * 48
        call fogo
        call placar
        call dress
        ld de, 0x8020 - 288
        jp stpal

; time is over: the one with more life won the round
timeup: ld hl, tover
        inc (hl)
        ld a, 200                       ; (after the voice's "K.O.")
        ld (kot), a
        ld a, (f2 + O_LIFE)
        ld b, a
        ld a, (f1 + O_LIFE)
        cp b
        jr z, tu_1
        ld hl, wins1
        jr nc, tu_2
        ld hl, wins2
        jr tu_2
tu_1:   ld hl, tover                    ; a draw: the round again
tu_2:   inc (hl)
        ret
; the round is over: two won, and it is the match
over:   ld a, (tover)
        cp 2
        jp z, reset
        ld ix, f1
        ld a, (wins1)
        cp 2
        jr z, ov_1
        ld ix, f2
        ld a, (wins2)
        cp 2
        jr z, ov_1
        ld hl, round
        inc (hl)
        jp reset
ov_1:   ld a, 255
        ld (champt), a
        ld a, (bcount)                  ; his face, his phrase, the stage in the dark
        and 1
        ld (frase), a
        xor a
        ld (sombra), a
        push ix
        ld a, (ix + O_WHO)
        ld c, PS_RYU * 16
        call rostop
        ld de, 0xBE00 - 288
        call stpal
        pop ix
        ld a, (arc)                     ; the ladder's next fight begins to load
        or a
        push ix
        call nz, fa_5
        pop ix
        ld a, (cam)                     ; he stands in the middle, alone
        add a, 128
        ld (ix + O_X), a
        ld a, 0
        adc a, a
        ld (ix + O_X + 1), a
        xor a
        ld (s1 + O_ON), a
        ld (s2 + O_ON), a
        ld (e1 + O_ON), a
        ld (e2 + O_ON), a
        ld (e3 + O_ON), a
        ld (f1 + O_CTIME), a
        ld (f2 + O_CTIME), a
        ret
; the winner's picture: four seconds, or a blow after the first one
champ:  dec a
        ld (champt), a
        jp z, again
        if NAR
        cp 252
        jr nz, ch_2
        ld a, 6                         ; "You"
        call say
        jr nz, ch_1
        ld a, 212
        ld (champt), a
        jr ch_1
ch_2:   cp 208                          ; "win", or "lose" to the computer
        jr nz, ch_4
        ld b, 7
        ld a, (wins2)
        cp 2
        jr nz, ch_3
        ld a, (aion)
        or a
        jr z, ch_3
        inc b
ch_3:   ld a, b
        call say
        jr ch_1
ch_4:
        endif
        cp 180
        jr nc, ch_1
        ld a, (pads + 2)
        ld hl, pads + 6
        or (hl)
        jp nz, again
ch_1:   call champion
        call winner
        jp advance
; IX = the match's winner
champion:
        ld ix, f1
        ld a, (wins1)
        cp 2
        ret z
        ld ix, f2
        ret

patch0: ld hl, queue                    ; the first picture, now
        ld (qr), hl
        ld (qw), hl
        xor a
        call patch
pa_6:   call pump
        ld a, (qn)
        or a
        jr nz, pa_6
        ret
; Z: the part C, all of it, is here
whole:  push bc
        call left
        pop bc
        ret nz
        jp xhe_1
; the picture A of a flat stage's animation: its pieces go to the hidden one of the two pictures,
; which is the one to show from now on (arenas.py: 1200h, a word a picture; then n, and n times
; x, y (2) in the sheet, x, y (2) on the stage, width, height)
patch:  ld l, a
        ld a, (stnf)                    ; nothing moves here
        dec a
        ret z
        ld h, 0
        add hl, hl
        ld de, 0x9200
        add hl, de
        ld a, (stage)
        add a, STAGEBANK
        ld (0x7000), a
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a
        ld a, (stpic)
        xor 1
        ld (stpic), a
        ld b, (hl)
        inc hl
        inc b
        dec b
        jr z, pa_2
pa_1:   push bc
        ex de, hl
        call qnew
        ex de, hl                       ; DE -> the command, HL -> the piece
        ld a, (stbank)
        ld c, a
        rlca
        rlca
        rlca
        rlca
        or c
        inc a                           ; from the next bank to this one
        ld (de), a
        inc de
        ld b, 2
pa_3:   ld a, (hl)
        inc hl
        ld (de), a
        inc de
        xor a
        ld (de), a
        inc de
        ld a, (hl)
        inc hl
        ld (de), a
        inc de
        ld a, (hl)
        inc hl
        dec b
        jr nz, pa_4
        ld c, a                         ; the second picture is 512 lines below
        ld a, (stpic)
        add a, a
        add a, c
pa_4:   ld (de), a
        inc de
        inc b
        djnz pa_3
        ld a, (hl)
        inc hl
        ld (de), a
        inc de
        or a
        ld a, 0
        jr nz, pa_5
        inc a
pa_5:   ld (de), a
        inc de
        ld a, (hl)
        inc hl
        ld (de), a
        inc de
        xor a
        ld (de), a
        inc de
        ld (de), a
        inc de
        ld (de), a
        inc de
        ld a, 0xD0
        ld (de), a
        pop bc
        djnz pa_1
pa_2:   ld a, 1
        ld (0x7000), a
        ret
logic:  ld a, (snst)                    ; a Super's shadow: the stage stands still
        ld hl, adiant                   ; so does it when the next one is being loaded
        or (hl)
        jr nz, lg_1
        ld hl, fart
        dec (hl)
        jr nz, lg_1
        ld a, (strate)
        ld (hl), a
        ld a, (farn)
        inc a
        ld hl, stnf
        cp (hl)
        jr c, lg_a
        xor a
lg_a:   ld b, a
        ld a, (stkind)                  ; a flat stage moves when all its pictures are here
        or a
        jr z, lg_b
        push bc
        ld a, (stseg)
        ld c, a
        call whole
        pop bc
        jr nz, lg_1
        push bc
        ld a, b
        call patch
        pop bc
lg_b:   ld a, b
lg_0:   ld (farn), a
lg_1:
        if SEQ
        ld hl, (vmus)                   ; 5.2 s after the "VS" began, or when it is here, the fight's song
        ld a, h
        or l
        jr z, lg_c
        ld a, (bcount)
        ld de, vmub
        ld b, a
        ld a, (de)
        ld c, a
        ld a, b
        ld (de), a
        sub c
        ld e, a
        ld d, 0
        or a
        sbc hl, de
        jr z, lg_e
        jr nc, lg_d
lg_e:   call pronta
        ld hl, 1
        jr nz, lg_d
        ld a, (who2)
        call qstart
        ld hl, 0
lg_d:   ld (vmus), hl
lg_c:
        endif
        ld a, (vst)
        or a
        jp nz, vslog
        ld a, (champt)
        or a
        jp nz, champ
        ld a, (kot)
        or a
        jr z, lg_2
        dec a
        ld (kot), a
        jp z, over
        cp 110                          ; the rays are over
        call z, raysoff
        ld a, (kot)
        if NAR
        cp 236
        ld a, 5                         ; "K.O."
        call z, say
        endif
lg_2:   ld a, (stopt)                   ; a hit stop: only the sparks move
        or a
        jr z, lg_3
        dec a
        ld (stopt), a
        ld hl, pads + 2
        call keep
        ld hl, pads + 6
        call keep
        jp effects
lg_3:   ld a, (superf)                  ; a Super opens: only he moves
        or a
        jr z, lg_4
        dec a
        ld (superf), a
        ld de, 0x8020 - 288             ; the light comes back
        call z, stpal
        ld ix, (superw)
        call against
        call advance
        jp effects
lg_4:   ld a, (introt)                  ; "LUTE!"
        or a
        jr z, lg_5
        dec a
        ld (introt), a
        if NAR
        cp 143                          ; "Round"
        jr nz, it_1
        xor a
        call say
        jr nz, it_3
        ld a, 100
        ld (introt), a
        jr it_3
it_1:   cp 97                           ; "One"
        jr nz, it_2
        ld a, (round)
        call say
        jr nz, it_3
        ld a, 56
        ld (introt), a
        jr it_3
it_2:   cp 48                           ; "Fight!"
        ld a, 4
        call z, say
it_3:
        endif
        xor a
        ld (pads), a
        ld (pads + 2), a
        ld (pads + 4), a
        ld (pads + 6), a
        jr lg_6
lg_5:   ld a, (kot)
        or a
        jr nz, lg_6
        ld hl, tmrc
        dec (hl)
        jr nz, lg_6
        ld (hl), TEMPO
        dec hl
        dec (hl)
        call z, timeup
lg_6:
        ld ix, f1
        call against
        ld iy, f2
        call face
        ld hl, pads
        call takepad
        call player
        call advance
        ld ix, f2
        call against
        ld iy, f1
        call face
        ld hl, pads + 4
        call takepad
        ld a, (aion)
        or a
        push af
        call nz, robot
        pop af
        call z, player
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

; HL -> presses just made; those of a stop wait in the next byte
keep:   ld a, (hl)
        inc hl
        or (hl)
        ld (hl), a
        ret
; HL = pad: to hold and hit2
takepad:
        ld a, (hl)
        ld (hold), a
        inc hl
        inc hl
        ld a, (hl)
        inc hl
        or (hl)
        ld (hl), 0
        ld (hit2), a
        ret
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

camera: ld a, (snst)
        or a
        ret nz
        ld hl, (f1 + O_X)
        ld de, (f2 + O_X)
        add hl, de
        srl h
        rr l
        ld de, 128
        or a
        sbc hl, de
        jr nc, cm_2
        ld hl, 0
cm_2:   ld a, (stcam)
        ld e, a
        ld d, 0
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
        xor a
        ld (hlow), a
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
        ld a, (tover)                   ; by time: the one with more life, nobody in a draw
        or a
        jr z, wi_1
        dec a
        ret nz
        ld a, (f1 + O_LIFE)
        ld b, a
        ld a, (f2 + O_LIFE)
        cp b
        jr nc, wi_2
        ld a, b
wi_2:   cp (ix + O_LIFE)
        ret nz
wi_1:   ld a, AN_VITORIA
        jp start
; the rays behind a round that a Super ends: their colours, the bars back
rays:   ld a, 1
        ld (sfin), a
        ld hl, T_RAIOS + 36
        jr ry_1
raysoff:
        ld hl, sfin
        ld a, (hl)
        or a
        ret z
        ld (hl), 0
        ld a, 2
        ld (hudf), a
        ld hl, T_RAIOS
ry_1:   ld a, 244
        call pal_at
        ld bc, 36 * 256 + VDP_PAL
        otir
        ret
; the stage's 160 colours from the table at DE of its bank, at the next blank
stpal:  ld (opalp), de
        ld a, 96
        ld (opal1), a
        ld a, 160
        ld (opaln), a
        ld a, (stage)
        add a, STAGEBANK
        ld (opal), a
        ret
; the 15 white colours, or the blue ones of the shadows: HL
azul:   ld a, PS_BRANCO * 16
        call pal_at
        ld bc, 48 * 256 + VDP_PAL
        otir
        ret
; the shadow a Super leaves: the fighter IX again, 18 dots behind, in blue
; (only in the opening's fights, whose pictures are elsewhere; else sombra.asm)
ghost:  ld a, (demo)
        or a
        ret z
        ld a, (superf)
        or a
        ret nz
        ld a, (ix + O_ANIM)
        cp AN_SUPER
        ret nz
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        push hl
        ld de, 18
        bit 0, (ix + O_MIR)
        jr z, gh_1
        ld de, 0 - 18
gh_1:   add hl, de
        ld (ix + O_X), l
        ld (ix + O_X + 1), h
        ld a, (ix + O_FLASH)
        push af
        ld (ix + O_FLASH), 1
        call fighter
        pop af
        ld (ix + O_FLASH), a
        pop hl
        ld (ix + O_X), l
        ld (ix + O_X + 1), h
        ret
; the Super: with a level of the gauge
super:  ld a, (ix + O_GAUGE)            ; a level of the gauge
        sub NIVEL
        ld (ix + O_GAUGE), a
        push ix
        ld de, 0xBE00 - 288
        call stpal
        ld hl, T_AZUL
        call azul
        pop ix
        ld a, 5
        ld (sombra), a
        ld a, 48
        ld (superf), a
        ld (superw), ix
        call snapon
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
        jp nz, winner
        call motion
        call holdback
        call flags
        bit F_LIVRE, a
        jp nz, pl_1
        ld a, (ix + O_ANIM)
        cp AN_ABAIXAR
        jr z, pl_c
        cp AN_LEVANTAR
        jr nz, pl_u
        ld a, (hit2)
        or a
        ret z
        jp pl_1
pl_u:   ld a, (ix + O_ANIM)
        cp AN_DEFESA
        jr z, pl_d
        cp AN_DEFESA_BAIXA
        jr z, pl_d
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
        cp NIVEL
        ret c
        jp super
; guarding: until he lets go or the danger is over
pl_d:   ld a, (hit2)
        or a
        jp nz, pl_1
        ld a, (ix + O_BACK)
        or a
        jr z, pl_e
        call danger
        jp z, pl_e
guard:  ld b, AN_DEFESA                 ; (also from robot)
        ld a, (hold)
        bit 3, a
        jp z, pl_l
        ld b, AN_DEFESA_BAIXA
        jp pl_l
pl_e:   ld a, AN_PARADO
        jp start
pl_c:   ld a, (ix + O_BACK)
        or a
        jr z, pl_c1
        call danger
        jr nz, guard
pl_c1:  ld a, (hit2)                    ; crouching: specials, low blows
        and 0xF0
        jp nz, pl_1
        ld a, (hit2)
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
        ld a, (ix + O_ME)
        or a
        jr nz, pl_g
        ld a, (syshit)
        bit 3, a
        ld b, AN_VITORIA
        jp nz, pl_go
pl_g:   ld a, (ix + O_BACK)
        or a
        jr z, pl_h
        call danger
        jp nz, guard
pl_h:   ld a, (hold)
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
; O_BACK: he holds away from the other one
holdback:
        ld a, (hold)
        ld c, a
        ld a, (ix + O_MIR)              ; faces right: away is left (bit 0)
        xor 1
        inc a
        and c
        ld (ix + O_BACK), a
        ret
; NZ: the other one attacks near, or his fireball comes
danger: push bc
        push ix
        ld iy, (foe)
        ld ix, (foe)
        ld a, (ix + O_ANIM)
        cp AN_SOCO
        jr c, dg_1
        cp AN_TATSUMAKI + 1
        jr c, dg_n
        cp AN_SUPER
        jr nz, dg_1
dg_n:   ld a, (ix + O_ANIM)
        cp AN_HADOUKEN
        jr z, dg_1
        pop ix
        push ix
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        ld e, (iy + O_X)
        ld d, (iy + O_X + 1)
        call dist
        cp 100
        jr c, dg_y
dg_1:   ld iy, s2                       ; the other one's fireball
        ld a, (iy + O_ME)
        pop ix
        push ix
        ld a, (ix + O_ME)
        or a
        jr z, dg_2
        ld iy, s1
dg_2:   ld a, (iy + O_ON)
        or a
        jr z, dg_0
        ld a, (iy + O_ANIM)
        cp FX_IMPACTO
        jr z, dg_0
        ld l, (ix + O_X)
        ld h, (ix + O_X + 1)
        ld e, (iy + O_X)
        ld d, (iy + O_X + 1)
        call dist
        cp 110
        jr nc, dg_0
dg_y:   pop ix
        pop bc
        or 1
        ret
dg_0:   pop ix
        pop bc
        xor a
        ret
; the last directions, and what they mean with a punch or a kick:
; 236 P Hadouken, 623 P Shoryuken, 214 K Tatsumaki, 236 PK Super,
; forward and a blow: the strong one
motion: ld a, (hold)                    ; 0 left 1 right 2 up 3 down
        bit 0, (ix + O_MIR)
        jr nz, mo_1
        ld c, a                         ; as if facing right
        and 0x0C
        ld b, a
        ld a, c
        rrca
        and 1
        or b
        ld b, a
        ld a, c
        rlca
        and 2
        or b
mo_1:   and 15
        ld c, a                         ; C: 0 back 1 forward 2 up 3 down
        ld b, 0
        ld hl, numpad
        add hl, bc
        ld a, (hl)
        or a
        jr z, mo_2
        cp (ix + O_H1)
        jr z, mo_2
        ld b, a
        ld a, (ix + O_H1 + 2)
        ld (ix + O_H1 + 3), a
        ld a, (ix + O_H1 + 1)
        ld (ix + O_H1 + 2), a
        ld a, (ix + O_H1)
        ld (ix + O_H1 + 1), a
        ld (ix + O_H1), b
        ld (ix + O_HT), 0
mo_2:   inc (ix + O_HT)
        ld a, (ix + O_HT)
        cp 18
        jr c, mo_3
        xor a                           ; too long ago: forgotten
        ld (ix + O_H1), a
        ld (ix + O_H1 + 1), a
        ld (ix + O_H1 + 2), a
        ld (ix + O_HT), a
mo_3:   ld a, (hit2)
        and 3
        ret z
        ld e, a                         ; E: 1 punch, 2 kick, 3 both
        ld a, (ix + O_H1)
        cp 6
        jr nz, mo_4
        ld a, (ix + O_H1 + 1)           ; ... 2 3 6 (after a 6: Shoryuken)
        cp 3
        jr nz, mo_f
        ld a, (ix + O_H1 + 2)
        cp 2
        jr nz, mo_f
        ld a, e
        cp 3
        ld d, 0x80
        jr z, mo_s
        cp 1
        jr nz, mo_f
        ld d, 0x10
        ld a, (ix + O_H1 + 3)
        cp 6
        jr nz, mo_s
        ld d, 0x20
mo_s:   ld a, (hit2)
        and 0xFC
        or d
        ld (hit2), a
        ld (ix + O_H1), 5               ; used
        ret
mo_4:   cp 3
        jr nz, mo_5
        ld a, (ix + O_H1 + 1)           ; 6 2 3
        cp 2
        ret nz
        ld a, (ix + O_H1 + 2)
        cp 6
        ret nz
        bit 0, e
        ret z
        ld d, 0x20
        jr mo_s
mo_5:   cp 4
        ret nz
        ld a, (ix + O_H1 + 1)           ; 2 1 4
        cp 1
        ret nz
        ld a, (ix + O_H1 + 2)
        cp 2
        ret nz
        bit 1, e
        ret z
        ld d, 0x40
        jr mo_s
mo_f:   bit 1, c                        ; (never with a jump)
        ld a, (hold)
        bit 2, a
        ret nz
        ld a, (hit2)                    ; forward held: strong
        ld d, a
        and 3
        rlca
        rlca
        ld e, a
        ld a, d
        and 0xFC
        or e
        ld (hit2), a
        ret
;                back/forward/up/down: 0 1 2 3 4 5 6 7 8 9 A B ...
numpad: db 0, 4, 6, 0, 8, 7, 9, 0, 2, 1, 3, 0, 0, 0, 0, 0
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
        call danger                     ; an attack: he guards three times in five
        jr nz, rb_d
        xor a
        ld (aiguard), a
        ld (ix + O_BACK), a
        ld a, (ix + O_ANIM)
        cp AN_DEFESA
        jp z, pl_e
        cp AN_DEFESA_BAIXA
        jp z, pl_e
        jr rb_1
rb_d:   ld a, (aiguard)
        or a
        jr nz, rb_e
        ld a, r
        and 0x7F
        cp 76
        ld a, 1
        jr c, rb_f
        inc a
rb_f:   ld (aiguard), a
rb_e:   dec a
        ld a, 0
        jr nz, rb_g
        inc a
rb_g:   ld (ix + O_BACK), a
        jr z, rb_1
        ld a, (ix + O_ANIM)
        cp AN_DEFESA
        jr z, rb_h
        cp AN_DEFESA_BAIXA
        jr z, rb_h
        call flags
        bit F_LIVRE, a
        jr z, rb_1
rb_h:   xor a
        ld (hold), a
        push ix                         ; low against the sweep
        ld ix, (foe)
        ld a, (ix + O_ANIM)
        pop ix
        cp AN_RASTEIRA
        jp nz, guard
        ld a, 8
        ld (hold), a
        jp guard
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
        ld hl, aitime
        ld a, (hl)
        or a
        jr z, rb_2
        dec (hl)
        ret
rb_2:   ld a, (ix + O_GAUGE)
        cp NIVEL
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
; pads: C held directions, B held blows -> held, blows, pressed (blows), kept
keys:   ld hl, ks0
        call scan
        ld a, (sys)
        cpl
        and c
        ld (syshit), a
        ld a, c
        ld (sys), a
        ld hl, k1d
        call scan
        push bc
        ld hl, k1b
        call scan
        pop de                          ; E = directions, C = blows
        ld a, 0x8F                      ; joystick 1 (bit 7: kana lamp off)
        call joy
        ld hl, pads
        call pad
        ld hl, k2d
        call scan
        push bc
        ld hl, k2b
        call scan
        pop de
        ld a, 0xCF
        call joy
        ld a, c                         ; the second player joins
        or e
        jr z, ky_n
        xor a
        ld (aion), a
ky_n:   ld a, (syshit)
        bit 2, a
        jr z, ky_m
        ld a, (aion)
        xor 1
        ld (aion), a
ky_m:   ld hl, pads + 4
pad:    ld (hl), e
        inc hl
        ld a, (hl)
        cpl
        and c
        ld (hl), c
        inc hl
        ld (hl), a
        ret
; A = PSG register 15: adds that joystick to E and C
joy:    ld b, a
        ld a, 15
        out (0xA0), a
        ld a, b
        out (0xA1), a
        ld a, 14
        out (0xA0), a
        in a, (0xA2)
        cpl
        ld b, a                         ; 0 up 1 down 2 left 3 right 4 A 5 B
        and 3
        rlca
        rlca
        or e
        ld e, a
        ld a, b
        rrca
        rrca
        and 3
        or e
        ld e, a
        ld a, b
        rlca
        rlca
        rlca
        rlca
        and 3
        or c
        ld c, a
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
ks0:    db 8, 0x01, 1, 4, 0x08, 2, 7, 0x08, 4, 3, 0x10, 8, 0xFF
k1d:    db 8, 0x10, 1, 8, 0x80, 2, 8, 0x20, 4, 8, 0x40, 8, 0xFF
k1b:    db 5, 0x80, 1, 5, 0x20, 2, 2, 0x40, 4, 5, 0x01, 8, 3, 0x01, 16, 5, 0x08, 32, 2, 0x80, 64, 3, 0x02, 128, 0xFF
k2d:    db 3, 0x80, 1, 4, 0x02, 2, 3, 0x40, 4, 4, 0x01, 8, 0xFF       ; J L I K
k2b:    db 5, 0x04, 1, 4, 0x10, 2, 1, 0x01, 4, 1, 0x02, 8, 5, 0x40, 16, 3, 0x20, 32, 4, 0x04, 64, 4, 0x20, 128, 0xFF ; U O 8 9 Y H M P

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
        if ABERT                        ; the opening's two black pages, by the VDP
        ld a, 0x88
        ld b, 30
        call wreg
        ld hl, vi_b
        call vi_c
        call vi_c
        endif
        xor a
        ld b, 28
        call wreg
        xor a
        ld b, 14
        call wreg
        xor a
        ld b, 15
        jp wreg
        if ABERT
vi_c:   ld a, 2
        ld b, 15
        call wreg
vi_d:   in a, (VDP_CTRL)
        rrca
        jr c, vi_d
        xor a
        ld b, 15
        call wreg
        ld a, 36
        ld b, 17
        call wreg
        ld bc, 11 * 256 + VDP_IND
        otir
        ret
vi_b:   db 0, 0, 0, 1, 0, 1, 0, 1, 0, 0, 0xC0
        db 0, 0, 0, 3, 0, 1, 0, 1, 0, 0, 0xC0
        endif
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
        include "abertura.asm"
        include "sombra.asm"
        if SEQ
        include "musica.asm"
        endif
bank0_end:
        ds 0x8000 - bank0_end, 0xFF
