// Data_Comparator (Fig. 3: data_comp)
`timescale 1ns/1ps
module data_comp #(
    parameter DW = 32
) (
    input  wire          rden,
    input  wire [DW-1:0] sram_data,
    input  wire [DW-1:0] expected_data,
    output wire          compare_error
);
    assign compare_error = rden & (sram_data != expected_data);
endmodule
