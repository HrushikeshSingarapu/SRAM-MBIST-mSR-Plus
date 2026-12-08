// Pass_Fail_Indicator (Fig. 3: pass_fail)
`timescale 1ns/1ps
module pass_fail (
    input  wire       test_done,
    input  wire [7:0] error_count,
    output wire       pass_led,
    output wire       fail_led
);
    assign pass_led = test_done & (error_count == 8'd0);
    assign fail_led = test_done & (error_count != 8'd0);
endmodule
