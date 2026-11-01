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
    output reg  [1:0] test_mode,     // 2'b00 normal, 2'b01 BIST
    output reg        alg_sel,       // 0 = March mSR+, 1 = March mSR
    output wire       test_start
);
    localparam INSTR_NORMAL  = 4'h0;
    localparam INSTR_MSRPLUS = 4'h1;
    localparam INSTR_MSR     = 4'h2;

    reg run_q;
    wire run = (jtag_instruction == INSTR_MSRPLUS) ||
               (jtag_instruction == INSTR_MSR);

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            run_q     <= 1'b0;
            test_mode <= 2'b00;
            alg_sel   <= 1'b0;
        end else begin
            run_q     <= run;
            test_mode <= run ? 2'b01 : 2'b00;
            if (run & ~run_q)
                alg_sel <= (jtag_instruction == INSTR_MSR);
        end
    end

    assign test_start = run & ~run_q;   // rising edge of a BIST instruction
endmodule
