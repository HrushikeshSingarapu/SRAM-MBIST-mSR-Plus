// BIST_Controller (Fig. 3: bist_ctrl)
// March sequencer. One memory operation per clock.
//
// alg_sel = 0 : March mSR+ (Fig. 1, Table II), 13 elements, 22N
//   S0  up(w0)          S7  up(r1,w0,w1)
//   S1  up(w1)          S8  down(r1,w0)
//   S2  up(r1,w0)       S9  down(r0,w1)
//   S3  up(r0)          S10 down(r1)
//   S4  up(r0)          S11 down(r1)
//   S5  up(r0,w1)       S12 down(r1,w0,r0)
//   S6  up(r1,w1)
//
// alg_sel = 1 : March mSR (Table III / Table VII), 6 elements, 13N
//   S0  up(w0)          S3  up(w1)
//   S1  up(w1,r1,w0)    S4  down(r1,w0,r0,w1)
//   S2  up(r0,r0)       S5  down(r1,r1)
`timescale 1ns/1ps
module bist_ctrl (
    input  wire       clk,
    input  wire       reset,
    input  wire       alg_sel,       // 0 = mSR+, 1 = mSR (latched at start)
    input  wire       test_start,
    input  wire       addr_last,     // from addr_gen: last address of element
    output reg        busy,
    output reg        test_done,
    output reg  [3:0] state,         // current March step S0..S12
    output wire       op_write,      // 1 = write, 0 = read (valid when busy)
    output wire       op_val,        // data bit of current op
    output wire       mem_wren,
    output wire       mem_rden,
    output wire       addr_load,     // load start address of an element
    output wire       addr_dir_load, // 0 = up, 1 = down (for addr_load)
    output wire       addr_step
);
    wire [3:0] LAST_STATE = alg_sel ? 4'd5 : 4'd12;

    // element ROM: {dir, nops[2:0], op0, op1, op2, op3}, op = {write, val}
    function [11:0] elem_rom;
        input       a;               // 0 = mSR+, 1 = mSR
        input [3:0] s;
        if (a) case (s)
            //               dir  nops  op0    op1    op2    op3
            4'd0 : elem_rom = {1'b0, 3'd1, 2'b10, 2'b00, 2'b00, 2'b00}; // up(w0)
            4'd1 : elem_rom = {1'b0, 3'd3, 2'b11, 2'b01, 2'b10, 2'b00}; // up(w1,r1,w0)
            4'd2 : elem_rom = {1'b0, 3'd2, 2'b00, 2'b00, 2'b00, 2'b00}; // up(r0,r0)
            4'd3 : elem_rom = {1'b0, 3'd1, 2'b11, 2'b00, 2'b00, 2'b00}; // up(w1)
            4'd4 : elem_rom = {1'b1, 3'd4, 2'b01, 2'b10, 2'b00, 2'b11}; // down(r1,w0,r0,w1)
            4'd5 : elem_rom = {1'b1, 3'd2, 2'b01, 2'b01, 2'b00, 2'b00}; // down(r1,r1)
            default: elem_rom = 12'd0;
        endcase
        else case (s)
            //               dir  nops  op0    op1    op2    op3
            4'd0 : elem_rom = {1'b0, 3'd1, 2'b10, 2'b00, 2'b00, 2'b00}; // up(w0)
            4'd1 : elem_rom = {1'b0, 3'd1, 2'b11, 2'b00, 2'b00, 2'b00}; // up(w1)
            4'd2 : elem_rom = {1'b0, 3'd2, 2'b01, 2'b10, 2'b00, 2'b00}; // up(r1,w0)
            4'd3 : elem_rom = {1'b0, 3'd1, 2'b00, 2'b00, 2'b00, 2'b00}; // up(r0)
            4'd4 : elem_rom = {1'b0, 3'd1, 2'b00, 2'b00, 2'b00, 2'b00}; // up(r0)
            4'd5 : elem_rom = {1'b0, 3'd2, 2'b00, 2'b11, 2'b00, 2'b00}; // up(r0,w1)
            4'd6 : elem_rom = {1'b0, 3'd2, 2'b01, 2'b11, 2'b00, 2'b00}; // up(r1,w1)
            4'd7 : elem_rom = {1'b0, 3'd3, 2'b01, 2'b10, 2'b11, 2'b00}; // up(r1,w0,w1)
            4'd8 : elem_rom = {1'b1, 3'd2, 2'b01, 2'b10, 2'b00, 2'b00}; // down(r1,w0)
            4'd9 : elem_rom = {1'b1, 3'd2, 2'b00, 2'b11, 2'b00, 2'b00}; // down(r0,w1)
            4'd10: elem_rom = {1'b1, 3'd1, 2'b01, 2'b00, 2'b00, 2'b00}; // down(r1)
            4'd11: elem_rom = {1'b1, 3'd1, 2'b01, 2'b00, 2'b00, 2'b00}; // down(r1)
            4'd12: elem_rom = {1'b1, 3'd3, 2'b01, 2'b10, 2'b00, 2'b00}; // down(r1,w0,r0)
            default: elem_rom = 12'd0;
        endcase
    endfunction

    reg  [1:0] op_idx;
    wire [11:0] cur  = elem_rom(alg_sel, state);
    wire [11:0] nxt  = elem_rom(alg_sel, state + 4'd1);
    wire [2:0]  nops = cur[10:8];
    reg  [1:0]  op;
    always @(*) begin
        case (op_idx)
            2'd0: op = cur[7:6];
            2'd1: op = cur[5:4];
            2'd2: op = cur[3:2];
            default: op = cur[1:0];
        endcase
    end

    wire last_op   = ({1'b0, op_idx} == nops - 3'd1);
    wire last_elem = (state == LAST_STATE);

    assign op_write      = op[1];
    assign op_val        = op[0];
    assign mem_wren      = busy &  op[1];
    assign mem_rden      = busy & ~op[1];
    assign addr_load     = test_start | (busy & last_op & addr_last & ~last_elem);
    wire [11:0] first = elem_rom(alg_sel, 4'd0);   // S0 is up(w0) in both
    assign addr_dir_load = test_start ? first[11] : nxt[11];
    assign addr_step     = busy & last_op & ~addr_last;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            busy      <= 1'b0;
            test_done <= 1'b0;
            state     <= 4'd0;
            op_idx    <= 2'd0;
        end else if (test_start && !busy) begin
            busy      <= 1'b1;
            test_done <= 1'b0;
            state     <= 4'd0;
            op_idx    <= 2'd0;
        end else if (busy) begin
            if (last_op) begin
                op_idx <= 2'd0;
                if (addr_last) begin
                    if (last_elem) begin
                        busy      <= 1'b0;
                        test_done <= 1'b1;
                    end else begin
                        state <= state + 4'd1;
                    end
                end
            end else begin
                op_idx <= op_idx + 2'd1;
            end
        end
    end
endmodule
