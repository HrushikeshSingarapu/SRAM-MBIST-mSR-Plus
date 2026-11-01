// Address_Generator (Fig. 3: addr_gen)
// Up (0 -> N-1) or down (N-1 -> 0) address counter.
`timescale 1ns/1ps
module addr_gen #(
    parameter AW = 8
) (
    input  wire          clk,
    input  wire          reset,
    input  wire          load,
    input  wire          dir_in,    // 0 = up, 1 = down
    input  wire          step,
    output reg  [AW-1:0] addr,
    output reg           dir,
    output wire          addr_last
);
    localparam [AW-1:0] TOP = {AW{1'b1}};

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            addr <= {AW{1'b0}};
            dir  <= 1'b0;
        end else if (load) begin
            dir  <= dir_in;
            addr <= dir_in ? TOP : {AW{1'b0}};
        end else if (step) begin
            addr <= dir ? addr - 1'b1 : addr + 1'b1;
        end
    end

    assign addr_last = dir ? (addr == {AW{1'b0}}) : (addr == TOP);
endmodule
