// Test_Mode_Control (Fig. 3: test_mode_ctrl)
// Decodes jtag_instruction[3:0], selects the March algorithm and issues a
// one-cycle test_start pulse.
//   4'h0 : normal (functional) mode
//   4'h1 : run March mSR+ BIST (proposed, 22N)
//   4'h2 : run March mSR  BIST (baseline, 13N) - for Table IV comparison
`timescale 1ns/1ps
module test_mode_ctrl (
    input  wire       clk,
    input  wire       reset,
    input  wire [3:0] jtag_instruction,
    input  wire       busy,
    output reg  [1:0] test_mode,     // 2'b00 normal, 2'b01 BIST
    output reg        alg_sel,       // 0 = March mSR+, 1 = March mSR
    output wire       test_start
);
    localparam INSTR_NORMAL  = 4'h0;
    localparam INSTR_MSRPLUS = 4'h1;
    localparam INSTR_MSR     = 4'h2;

    reg       run_q;
    reg [3:0] instr_q;
    wire run = (jtag_instruction == INSTR_MSRPLUS) ||
               (jtag_instruction == INSTR_MSR);

    // Start only when idle on a new BIST instruction (0->BIST or mSR+<->mSR).
    assign test_start = ~busy & run & (~run_q | (jtag_instruction != instr_q));

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            run_q     <= 1'b0;
            instr_q   <= INSTR_NORMAL;
            test_mode <= 2'b00;
            alg_sel   <= 1'b0;
        end else begin
            run_q     <= run;
            instr_q   <= jtag_instruction;
            test_mode <= (run | busy) ? 2'b01 : 2'b00;
            if (test_start)
                alg_sel <= (jtag_instruction == INSTR_MSR);
        end
    end
endmodule
