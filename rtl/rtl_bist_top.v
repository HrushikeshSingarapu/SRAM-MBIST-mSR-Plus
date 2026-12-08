// RTL-BIST IP core top (Fig. 3).
// Paper ports: clk, reset, jtag_instruction[3:0], sram_read_data[31:0] ->
//   fail_led, pass_led, test_done, error_count[7:0], sram_addr[7:0],
//   sram_write_data[31:0].
// Added (needed to drive a real SRAM / match the march_tb waveforms):
//   sram_wren, sram_rden, fail, fail_addr, bist_state, op_count.
//
// ALG_MODE (build-time choice, used for separate power/area reports):
//   2 = both algorithms, chosen at run time by jtag_instruction (default)
//   0 = March mSR+ only  (mSR step table removed by synthesis)
//   1 = March mSR  only  (mSR+ step table removed by synthesis)
// In ALG_MODE 0/1 any BIST instruction (4'h1 or 4'h2) runs the built-in algorithm.
// Read interface assumption: zero-cycle asynchronous read SRAM (sram_read_data
// valid on the same clock cycle that sram_rden & sram_addr are asserted;
// sampled at the following posedge clk by fault_log).
`timescale 1ns/1ps
module rtl_bist_top #(
    parameter AW = 8,
    parameter DW = 32,
    parameter ALG_MODE = 2,
    parameter OW = (AW <= 11) ? 16 : (AW + 5)
) (
    input  wire          clk,
    input  wire          reset,
    input  wire [3:0]    jtag_instruction,
    input  wire [DW-1:0] sram_read_data,
    output wire [AW-1:0] sram_addr,
    output wire [DW-1:0] sram_write_data,
    output wire          sram_wren,
    output wire          sram_rden,
    output wire          fail,          // compare error on this read
    output wire [AW-1:0] fail_addr,     // first failing address (FF = none)
    output wire          test_done,
    output wire [7:0]    error_count,
    output wire          pass_led,
    output wire          fail_led,
    output wire [3:0]    bist_state,    // S0..S12
    output wire [OW-1:0] op_count
);
    wire [1:0]    test_mode;
    wire          test_start;
    wire          alg_sel_rt;      // run-time choice from test_mode_ctrl
    wire          alg_sel = (ALG_MODE == 0) ? 1'b0 :
                            (ALG_MODE == 1) ? 1'b1 : alg_sel_rt;
    wire          busy, op_write, op_val;
    wire          addr_load, addr_dir_load, addr_step, addr_last, addr_dir;
    wire [DW-1:0] test_pattern;
    wire [7:0]    err_cnt_log;
    wire [1:0]    fail_type;
    wire [AW-1:0] last_addr;

    test_mode_ctrl test_mode_ctrl (
        .clk(clk), .reset(reset), .jtag_instruction(jtag_instruction),
        .busy(busy), .test_mode(test_mode), .alg_sel(alg_sel_rt),
        .test_start(test_start));

    bist_ctrl bist_ctrl (
        .clk(clk), .reset(reset), .alg_sel(alg_sel), .test_start(test_start),
        .addr_last(addr_last), .busy(busy), .test_done(test_done),
        .state(bist_state), .op_write(op_write), .op_val(op_val),
        .mem_wren(sram_wren), .mem_rden(sram_rden),
        .addr_load(addr_load), .addr_dir_load(addr_dir_load),
        .addr_step(addr_step));

    addr_gen #(.AW(AW)) addr_gen (
        .clk(clk), .reset(reset), .load(addr_load), .dir_in(addr_dir_load),
        .step(addr_step), .addr(sram_addr), .dir(addr_dir),
        .addr_last(addr_last));

    pattern_gen #(.DW(DW)) pattern_gen (
        .op_val(op_val), .test_pattern(test_pattern));

    data_comp #(.DW(DW)) data_comp (
        .rden(sram_rden), .sram_data(sram_read_data),
        .expected_data(test_pattern), .compare_error(fail));

    fault_log #(.AW(AW)) fault_log (
        .clk(clk), .reset(reset), .clear(test_start), .error_flag(fail),
        .error_addr(sram_addr), .error_type({1'b1, op_val}),
        .error_count(err_cnt_log), .fail_addr(fail_addr),
        .fail_type(fail_type));

    status_mon #(.AW(AW), .OW(OW)) status_mon (
        .clk(clk), .reset(reset), .clear(test_start),
        .mem_access(sram_wren | sram_rden), .current_addr(sram_addr),
        .error_count_in(err_cnt_log), .last_addr(last_addr),
        .error_count(error_count), .op_count(op_count));

    pass_fail pass_fail (
        .test_done(test_done), .error_count(error_count),
        .pass_led(pass_led), .fail_led(fail_led));

    assign sram_write_data = test_pattern;
endmodule
