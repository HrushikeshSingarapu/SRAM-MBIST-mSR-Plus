// Fault_Logger (Fig. 3: fault_log)
// Counts failing reads (saturating 8-bit), latches the first failing address
// (0xFF = no fail, as in the paper's waveforms) and its error type.
//   error_type: 2'b10 = expected 0 read wrong, 2'b11 = expected 1 read wrong
`timescale 1ns/1ps
module fault_log #(
    parameter AW = 8
) (
    input  wire          clk,
    input  wire          reset,
    input  wire          clear,
    input  wire          error_flag,
    input  wire [AW-1:0] error_addr,
    input  wire [1:0]    error_type,
    output reg  [7:0]    error_count,
    output reg  [AW-1:0] fail_addr,
    output reg  [1:0]    fail_type
);
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            error_count <= 8'd0;
            fail_addr   <= {AW{1'b1}};
            fail_type   <= 2'b00;
        end else if (clear) begin
            error_count <= 8'd0;
            fail_addr   <= {AW{1'b1}};
            fail_type   <= 2'b00;
        end else if (error_flag) begin
            if (error_count != 8'hFF)
                error_count <= error_count + 8'd1;
            if (error_count == 8'd0) begin
                fail_addr <= error_addr;
                fail_type <= error_type;
            end
        end
    end
endmodule
