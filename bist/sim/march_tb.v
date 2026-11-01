// march_tb: testbench for the RTL-BIST IP core + March mSR+.
// Signal names match the paper's ModelSim figures (Figs. 13-23):
//   clk, start_test, data_read, fail, fail_addr, addr_test, wren,
//   data_write, finish_test
// Usage: vvp sim.vvp +CASE=<0..10> [+ALG=0|1] [+PRIM=k] [+VCD=<file.vcd>]
//   ALG=0 (default) March mSR+ (jtag_instruction 4'h1)
//   ALG=1           March mSR  (jtag_instruction 4'h2)
`timescale 1ns/1ps
module march_tb;
    localparam AW = 8, DW = 32;

    reg           clk = 1'b0;
    reg           reset = 1'b1;
    reg           start_test = 1'b0;
    reg  [3:0]    fault_case = 4'd0;
    reg           alg = 1'b0;            // 0 = mSR+, 1 = mSR

    wire [DW-1:0] data_read;
    wire [DW-1:0] data_write;
    wire [AW-1:0] addr_test;
    wire [AW-1:0] fail_addr;
    wire          wren, rden, fail, finish_test;
    wire [7:0]    error_count;
    wire          pass_led, fail_led;
    wire [3:0]    state;
    wire [15:0]   op_count;

    always #10 clk = ~clk;                 // 50 MHz, as in the paper

    rtl_bist_top #(.AW(AW), .DW(DW)) dut (
        .clk(clk), .reset(reset),
        .jtag_instruction(start_test ? (alg ? 4'h2 : 4'h1) : 4'h0),
        .sram_read_data(data_read),
        .sram_addr(addr_test), .sram_write_data(data_write),
        .sram_wren(wren), .sram_rden(rden),
        .fail(fail), .fail_addr(fail_addr), .test_done(finish_test),
        .error_count(error_count), .pass_led(pass_led), .fail_led(fail_led),
        .bist_state(state), .op_count(op_count));

    fault_sram #(.AW(AW), .DW(DW)) mem (
        .clk(clk), .fault_case(fault_case), .addr(addr_test),
        .wren(wren), .rden(rden), .wdata(data_write), .rdata(data_read));

    // log every failing read: state, address, expected, got
    always @(posedge clk)
        if (fail)
            $display("FAILREAD S%0d addr=0x%02X exp=%08x got=%08x",
                     state, addr_test, data_write, data_read);

    integer c, p, j, a;
    time    t_start, t_end;
    reg [8*64-1:0] vcd;

    initial begin
        if (!$value$plusargs("CASE=%d", c)) c = 0;
        fault_case = c;
        if (!$value$plusargs("ALG=%d", a)) a = 0;
        alg = (a != 0);
        // +PRIM=k : keep only fault k of the case (single-primitive sweep)
        if ($value$plusargs("PRIM=%d", p)) begin
            #1;
            for (j = 0; j < 8; j = j + 1)
                if (j != p) mem.ft[j] = 4'd0;
        end
        if ($value$plusargs("VCD=%s", vcd)) begin
            $dumpfile(vcd);
            $dumpvars(0, march_tb);
        end
        // stimulus changes on the falling edge: no race with the DUT
        repeat (3) @(negedge clk);
        reset = 1'b0;
        repeat (2) @(negedge clk);
        start_test = 1'b1;               // jtag_instruction = 4'h1 mSR+ / 4'h2 mSR
        t_start = $time;
        @(posedge finish_test);
        t_end = $time;
        @(negedge clk);
        start_test = 1'b0;
        repeat (4) @(negedge clk);
        // clock cycles from start_test to finish_test (start is 10 ns before a rising edge)
        if (alg) $write("RESULT alg=mSR  ");
        else     $write("RESULT alg=mSR+ ");
        $display("case=%0d status=%s first_fail=0x%02X errors=%0d ops=%0d cycles=%0d pass_led=%b fail_led=%b",
                 c, pass_led ? "PASS" : "FAIL", fail_addr, error_count,
                 op_count, (t_end - t_start + 10) / 20, pass_led, fail_led);
        $finish;
    end
endmodule
