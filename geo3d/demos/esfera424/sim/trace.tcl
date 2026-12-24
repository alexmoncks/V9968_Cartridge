# log every OUT to 99h-9Fh between flip N-1 and flip N, with VRAM before
set renderer none
set throttle off
set N $env(N); set on 0; set T [open trace.txt w]
proc u {a} { expr {[debug read memory $a] + 256*[debug read memory [expr {$a+1}]]} }
proc w {} { global T; puts $T "[expr {$::wp_last_address & 255}] $::wp_last_value [machine_info time]" }
proc fl {} { global N on; if {[machine_info time] < 4} return; set n [u 0xC007]
  if {$n == $N-1 && !$on} { set on 1; set o [open pre.bin w]; fconfigure $o -translation binary; puts -nonewline $o [debug read_block "physical VRAM" 0 1310720]; close $o
    puts $::T "R51 [lmap i {51 52 53 54 55 56 57 58} {debug read {VDP regs} $i}]"
    debug set_watchpoint write_io {0x99 0x9F} {} w }
  if {$n == $N} { set o [open post.bin w]; fconfigure $o -translation binary; puts -nonewline $o [debug read_block "physical VRAM" 0 1310720]; close $o; puts $::T "BANK [debug read {VDP regs} 29]"; close $::T; exit } }
debug set_watchpoint write_mem 0xC008 {} fl
after time 60 exit
