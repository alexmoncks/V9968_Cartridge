#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Alex Moncks
#
# build.sh - builds VECTOR RAID, the 1024 KB ASCII16 MegaROM (WSL: z80asm
# 1.8, ~/venv/bin/python)
#   out/VECTOR_RAID_98.ROM  V9968 at 98h (the openMSX V9968 fork, -ext geo3d)
#   out/VECTOR_RAID_88.ROM  V9968 cartridge at 88h (real hardware)
#   out/bankmap.txt         what is in every bank
#   out/labels_98.txt ...   the kernel's labels (the tests read them)
# Usage: build.sh [--assets] [--profile 98|88|all] [--music SLOT=FILE]...
#                 [--music-dir DIR] [--music-targets psg,scc,opl,mod]
#                 [--music-drop] [--music-mod-play] [--music-credit TEXT]
#   --assets   regenerate the art, models and bosses (tools/raid_assets.py)
#   --music    a MIDI or ProTracker MOD file for a slot: title, stage1 ...
#              stage7, boss, clear, gameover, ending, midboss, finalboss,
#              hiscore, escape (tools/stage.py SLOTS). Converted for PSG,
#              SCC + PSG and OPL FM + PSG (rom/music.py, in the game mode of
#              tools/music_game.py); the best chip found at boot plays it.
#              A MOD for title, hiscore or ending also goes in as a MOD for
#              the MoonSound's wave part (rom/geo3d_modplay.asm).
#   --music-dir DIR          DIR/<slot>.mod or DIR/<slot>.mid for every slot
#                            (geo3d/game/music/ is git-ignored for this)
#   --music-targets LIST     leave out targets (default psg,scc,opl,mod)
#   --music-drop             when the music does not fit, drop the lowest
#                            slots (design.md 13.5) instead of failing
#   --music-mod-play         a MOD in a stage's slot plays as a MOD too
#                            (loaded with the stage; costs frame time)
#   --music-credit TEXT      the ending's music line (default: the files' names)
# Relative paths are taken from the directory build.sh is started in.
# Without --music the ROM is silent apart from the PSG sound effects. Music
# you do not own, and ROMs built with it, stay out of the repository (out/
# and music/ are ignored).
# The 64 KB game of the first release builds with build64.sh.
set -e
here=$PWD
cd "$(dirname "$0")"
PY=${PY:-~/venv/bin/python}
mkdir -p out
abspath() { case $1 in /*|~*) echo "$1" ;; *) echo "$here/$1" ;; esac; }
args=()
assets=0
want=
for a in "$@"; do
  if [ -n "$want" ]; then
    case $want in
      --music) args+=("--music" "${a%%=*}=$(abspath "${a#*=}")") ;;
      --music-dir) args+=("--music-dir" "$(abspath "$a")") ;;
      *) args+=("$want" "$a") ;;
    esac
    want=
    continue
  fi
  case $a in
    --assets) assets=1 ;;
    --music|--music-dir|--music-targets|--profile|--music-credit) want=$a ;;
    --music=*) v=${a#--music=}; args+=("--music" "${v%%=*}=$(abspath "${v#*=}")") ;;
    --music-dir=*) args+=("--music-dir" "$(abspath "${a#--music-dir=}")") ;;
    *) args+=("$a") ;;
  esac
done
[ -z "$want" ] || { echo "$want: a value is missing"; exit 2; }
if [ $assets = 1 ] || [ ! -f out/raid/roster.json ]; then
  (cd tools && $PY raid_assets.py)
fi
# z80asm 1.8 assembles "ld a, R_x" / "ld a, I_x" as "ld a, r" / "ld a, i"
if grep -n -iE "^[^;]*ld +a, *[ri]_" src/*.asm; then
  echo "ld a, R_... / I_... is read as the R / I register: use another name"; exit 1
fi
(cd tools && $PY rompack.py "${args[@]}")
ls -l out/VECTOR_RAID_*.ROM
