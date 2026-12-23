// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Alex Moncks
`timescale 1ns/1ps
// Testbench for geo3d_engine: replays the Z80 byte stream produced by
// gen_scenes.py and logs every command the engine sends to a behavioural
// model of the V9968 command engine. The log is compared by check_scenes.py.
module tb_engine;
    reg        clk = 0;
    reg        rst = 1;
    reg        sel = 0, wr_stb = 0, rd_stb = 0;
    reg  [7:0] din = 0;
    wire [7:0] dout;
    wire       cmd_wr;
    wire [5:0] cmd_num;
    wire [7:0] cmd_data;
`ifdef NO_FILL_SPAN
    wire       cmd_fill_span = 1'b0;   // v1.0.0's engine has no fill-span tag
`else
    wire       cmd_fill_span;
`endif
    reg        cmd_ce = 0;
    wire       run_busy;

    always #5.82 clk = ~clk;   // ~85.9 MHz, same as the V9968 core clock

    geo3d_engine dut (
        .clk(clk), .rst(rst),
        .sel(sel), .wr_stb(wr_stb), .rd_stb(rd_stb), .din(din), .dout(dout),
        .cmd_wr(cmd_wr), .cmd_num(cmd_num), .cmd_data(cmd_data),
`ifndef NO_FILL_SPAN
        .cmd_fill_span(cmd_fill_span),
`endif
        .cmd_ce(cmd_ce),
        .run_busy(run_busy)
    );

    // ------------------------------------------------ V9968 command model
    reg [7:0] vreg [32:58];
    integer   ce_delay, ce_hold, violations, ncmd;
    integer   fo;
    reg       started;

    always @(posedge clk) begin
        if (rst) begin
            cmd_ce <= 0; ce_delay <= 0; ce_hold <= 0; started <= 0;
        end else begin
            if (cmd_wr) begin
                if (cmd_ce || started) violations = violations + 1;
                vreg[cmd_num] <= cmd_data;
                // the tag must be the same on every write of a command
                if (cmd_num != 6'd46 && cmd_fill_span != fill_last && !fill_first) fill_mix = 1;
                fill_last = cmd_fill_span; fill_first = (cmd_num == 6'd46);
                if (cmd_num == 6'd46) begin
                    started  <= 1;
                    ce_delay <= 2;            // ff_start, then ff_command_execute
                    // +hs=1: how long the V9968 takes in high-speed mode, in
                    // engine clocks (LINE 7.0 and LRMM 11.6 clocks of 85.9 MHz
                    // a pixel, geo3d/README.md); otherwise any short time
                    if (hs_timing)
                        ce_hold <= (cmd_data[7:4] == 4'h3)
                                   ? (58 * {vreg[41][2:0], vreg[40]}) / 10
                                   : (7 * ({vreg[41][2:0], vreg[40]} + 1)) / 2;
                    else
                        ce_hold <= 6 + (vreg[40] % 29) + (($random & 7));
                    ncmd = ncmd + 1;
                    if (ffill != 0)
                        $fwrite(ffill, "%s %0d %0d %02x\n", (cmd_data[7:4] == 4'h3) ? "M" : "L",
                                cmd_fill_span | (fill_mix << 1), {vreg[43], vreg[42]}, vreg[45]);
                    fill_mix = 0;
                    if (cmd_data[7:4] == 4'h3)
                        $fwrite(fo, "M %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x\n",
                                vreg[32], vreg[33], vreg[34], vreg[35], vreg[36], vreg[37], vreg[38],
                                vreg[39], vreg[40], vreg[41], vreg[42], vreg[43], vreg[44], vreg[45],
                                vreg[47], vreg[48], vreg[49], vreg[50], cmd_data);
                    else
                        $fwrite(fo, "L %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x %02x\n",
                                vreg[36], vreg[37], vreg[38], vreg[39], vreg[40], vreg[41],
                                vreg[42], vreg[43], vreg[44], vreg[45], cmd_data);
                end
            end
            if (started) begin
                if (ce_delay > 1) ce_delay <= ce_delay - 1;
                else if (!cmd_ce) begin cmd_ce <= 1; end
                else if (ce_hold > 0) ce_hold <= ce_hold - 1;
                else begin cmd_ce <= 0; started <= 0; end
            end
        end
    end

    // ------------------------------------------------ Z80 bus tasks
    task io_wr(input s, input [7:0] d);
        begin
            @(negedge clk); sel = s; din = d; wr_stb = 1;
            @(negedge clk); wr_stb = 0;
            repeat (2) @(negedge clk);
        end
    endtask

    task io_rd(input s, output [7:0] d);
        begin
            @(negedge clk); sel = s; rd_stb = 1;
            @(negedge clk); rd_stb = 0; d = dout;
            repeat (2) @(negedge clk);
        end
    endtask

    // ------------------------------------------------ stimulus replay
    integer fi, r, a, b, frames, maxcyc, cyc;
    reg [8*4-1:0] op;
    reg [7:0] st, k0, k1, k2, k3, k4, k5;
    // +fill=<file>: the fill-span tag of every command, one line per R#46
    // write ("<L|M> <tag> <NY> <ARG>"; tag 2 or 3: it changed within the
    // command's writes)
    integer ffill, fill_mix;
    reg fill_last, fill_first;
    reg [8*64-1:0] fill_name;
    initial begin
        ffill = 0; fill_mix = 0; fill_last = 0; fill_first = 1;
        if ($value$plusargs("fill=%s", fill_name)) ffill = $fopen(fill_name, "w");
    end

    integer t_start;
    reg [8*64-1:0] stim_name, got_name, time_name;
    // +time=<file>: engine clocks with RUN busy = 1 in each frame, one line
    // per F marker ("<frame> <clocks>")
    integer ft, busy_cyc, hs_timing, gi;
    initial begin
        ft = 0; busy_cyc = 0; hs_timing = 0;
        if ($value$plusargs("hs=%d", hs_timing)) ;
        if ($value$plusargs("time=%s", time_name)) ft = $fopen(time_name, "w");
    end
    always @(posedge clk) if (run_busy) busy_cyc = busy_cyc + 1;

    // +ec=<file>: the producer's clock, for the emulators that model the
    // engine's time (blueMSX+): the clocks since RUN was written, not
    // counting those the producer spends stalled on the holding register
    // (E_BUILD or D_SPAN with a command still held). One line per command
    // as it enters the holding register ("C <clock>"), one when the
    // producer reaches R_DRAIN ("E <clock>"), one per F marker ("F <n>").
    integer fe, pc, ec_on, ec_drained;
    reg [8*64-1:0] ec_name;
    wire ec_build = (dut.st == 7'd21);                    // E_BUILD
    wire ec_span  = (dut.st == 7'd54) && dut.span_ok;     // D_SPAN with a span
    initial begin
        fe = 0; pc = 0; ec_on = 0; ec_drained = 0;
        if ($value$plusargs("ec=%s", ec_name)) fe = $fopen(ec_name, "w");
    end
    always @(posedge clk) if (fe != 0) begin
        if (dut.run_req) begin
            pc = 0; ec_on = 1; ec_drained = 0;
        end else if (ec_on) begin
            if ((ec_build || ec_span) && dut.hold_valid) begin
                // stalled: the clock does not count
            end else begin
                pc = pc + 1;
                if (ec_build || ec_span) $fwrite(fe, "C %0d\n", pc);
                if (dut.st == 7'd23 && !ec_drained) begin   // R_DRAIN
                    $fwrite(fe, "E %0d\n", pc);
                    ec_drained = 1;
                end
            end
            if (!run_busy && ec_drained) ec_on = 0;
        end
    end

    initial begin
        violations = 0; ncmd = 0; frames = 0; maxcyc = 0;
        if (!$value$plusargs("stim=%s", stim_name)) stim_name = "scenes_stim.txt";
        if (!$value$plusargs("got=%s",  got_name))  got_name  = "scenes_got.txt";
        fi = $fopen(stim_name, "r");
        fo = $fopen(got_name, "w");
        repeat (5) @(negedge clk);
        rst = 0;
        repeat (5) @(negedge clk);

        while (!$feof(fi)) begin
            r = $fscanf(fi, "%s", op);
            if (r == 1) begin
                if (op[7:0] == "W") begin
                    r = $fscanf(fi, "%d %h", a, b);
                    io_wr(a[0], b[7:0]);
                end else if (op[7:0] == "R") begin
                    cyc = 0;
                    st = 8'h01;
                    while (st[0]) begin
                        io_rd(0, st);
                        cyc = cyc + 4;
                    end
                    if (cyc > maxcyc) maxcyc = cyc;
                end else if (op[7:0] == "K") begin
                    io_wr(0, 8'h4A);
                    io_rd(1, k0); io_rd(1, k1); io_rd(1, k2);
                    io_rd(1, k3); io_rd(1, k4); io_rd(1, k5);
                    $fwrite(fo, "K %02x%02x %02x%02x %02x%02x\n", k1, k0, k3, k2, k5, k4);
                end else if (op[7:0] == "G") begin
                    // G <index, hex> <count>: read registers (v2.0)
                    r = $fscanf(fi, "%h %d", a, b);
                    io_wr(0, a[7:0]);
                    $fwrite(fo, "G %02x", a[7:0]);
                    for (gi = 0; gi < b; gi = gi + 1) begin
                        io_rd(1, k0);
                        $fwrite(fo, " %02x", k0);
                    end
                    $fwrite(fo, "\n");
                end else if (op[7:0] == "F") begin
                    r = $fscanf(fi, "%d", a);
                    $fwrite(fo, "F %0d\n", a);
                    if (ft != 0) $fwrite(ft, "%0d %0d\n", a, busy_cyc);
                    if (fe != 0) $fwrite(fe, "F %0d\n", a);
                    busy_cyc = 0;
                    frames = frames + 1;
                end
            end
        end
        $fclose(fo);
        $display("Quadros: %0d, comandos LINE emitidos: %0d, violacoes de CE: %0d, maior RUN: %0d ciclos",
                 frames, ncmd, violations, maxcyc);
        $finish;
    end
endmodule
