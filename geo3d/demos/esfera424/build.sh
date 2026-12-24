#!/bin/bash
# SPDX-License-Identifier: MIT
# build.sh [pace] - out/ESFERA424_98.ROM (openMSX) and _88.ROM (cartridge);
# pace: vertical blanks per picture (default 2 = 30 pictures a second)
set -e
cd "$(dirname "$0")"; PACE=${1:-2}
python3 gen_assets.py --pace $PACE
for p in 98 88; do
  printf 'PORT_BASE: equ 0x%s\nPACE: equ %d\nROTSTEP: equ %d\n' $p $PACE $PACE > out/ports.asm
  z80asm -o out/bank0_$p.bin --label=out/labels_$p.txt esfera424.asm
  python3 - $p <<'PY'
import sys
b = lambda f: open("out/" + f, "rb").read()
r = b(f"bank0_{sys.argv[1]}.bin") + b("bank1.bin") + b("hud.bin"); assert len(r) == 0xC000, len(r)
open(f"out/ESFERA424_{sys.argv[1]}.ROM", "wb").write(r.ljust(0x40000, b"\0") + b("tex.bin"))
PY
  python3 ../../tools/mapper_guess.py --expect ASCII16 --margin 16 out/ESFERA424_$p.ROM > /dev/null
done
ls -l out/*.ROM
