// Status_Monitor (Fig. 3: status_mon)
// Registers the current address / error count and counts memory operations.
// op_count gives the test complexity directly from hardware (22N for mSR+).
`timescale 1ns/1ps
module status_mon #(
    parameter AW = 8,
    parameter OW = (AW <= 11) ? 16 : (AW + 5)
) (
    input  wire          clk,
    input  wire          reset,
    input  wire          clear,
    input  wire          mem_access,     // wren | rden
    input  wire [AW-1:0] current_addr,
    input  wire [7:0]    error_count_in,
    output reg  [AW-1:0] last_addr,
    output wire [7:0]    error_count,
    output reg  [OW-1:0] op_count
);
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            last_addr <= {AW{1'b0}};
            op_count  <= {OW{1'b0}};
        end else if (clear) begin
            last_addr <= {AW{1'b0}};
            op_count  <= {OW{1'b0}};
        end else if (mem_access) begin
            last_addr <= current_addr;
            if (op_count != {OW{1'b1}})
                op_count <= op_count + {{(OW-1){1'b0}}, 1'b1};
        end
    end

    assign error_count = error_count_in;
endmodule
