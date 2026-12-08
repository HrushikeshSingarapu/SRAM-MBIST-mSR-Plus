// Pattern_Generator (Fig. 3: pattern_gen)
// Solid data background: op value 0 -> 00000000, 1 -> FFFFFFFF.
// The same pattern is the write data and the expected read data.
`timescale 1ns/1ps
module pattern_gen #(
    parameter DW = 32
) (
    input  wire          op_val,
    output wire [DW-1:0] test_pattern
);
    assign test_pattern = {DW{op_val}};
endmodule
