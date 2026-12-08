// Board top for XC7Z020CLG484-1 (ZedBoard pinout in fpga/zedboard.xdc).
// Puts the RTL-BIST IP core and a 256 x 32 on-chip SRAM inside the FPGA,
// like the paper's FPGA setup (IP core + embedded memory), so only
// clock, a button, 3 switches and 8 LEDs leave the chip.
//
//   clk100     100 MHz board clock  -> MMCM -> 50 MHz BIST clock (paper: 50 MHz)
//   btn_reset  BTNC, reset
//   sw_alg[0]  SW0 up = run March mSR+  (jtag_instruction 4'h1)
//   sw_alg[1]  SW1 up = run March mSR   (jtag_instruction 4'h2)
//              (only one of SW0/SW1 up at a time; both down = normal mode)
//   sw_fault   SW7 up = inject SAF: 0x10 stuck-at-0, 0x11 stuck-at-1 (CASE 1)
//   led[0] PASS   led[1] FAIL   led[2] test_done
//   led[7:3] error_count[4:0] in binary (SAF: mSR+ = 12, mSR = 7, same as simulation)
`timescale 1ns/1ps
module fpga_top #(
    parameter ALG_MODE = 2          // 0 = mSR+ only, 1 = mSR only, 2 = both
) (
    input  wire       clk100,
    input  wire       btn_reset,
    input  wire [1:0] sw_alg,
    input  wire       sw_fault,
    output wire [7:0] led
);
    // ---------------- 100 MHz -> 50 MHz (VCO 1000 MHz, /20) ----------------
    wire clkfb, clk50_unbuf, locked, clk;
    MMCME2_BASE #(
        .CLKIN1_PERIOD   (10.0),
        .DIVCLK_DIVIDE   (1),
        .CLKFBOUT_MULT_F (10.0),
        .CLKOUT0_DIVIDE_F(20.0)
    ) u_mmcm (
        .CLKIN1  (clk100),
        .CLKFBIN (clkfb),
        .CLKFBOUT(clkfb),
        .CLKOUT0 (clk50_unbuf),
        .LOCKED  (locked),
        .PWRDWN  (1'b0),
        .RST     (1'b0)
    );
    BUFG u_bufg (.I(clk50_unbuf), .O(clk));

    // ---------------- reset and switch synchronisers ----------------
    wire      arst = btn_reset | ~locked;
    reg [1:0] rst_sync;
    always @(posedge clk or posedge arst)
        if (arst) rst_sync <= 2'b11;
        else                     rst_sync <= {rst_sync[0], 1'b0};
    wire reset = rst_sync[1];

    reg [2:0] sw_q1, sw_q2;
    always @(posedge clk) begin
        sw_q1 <= {sw_fault, sw_alg};
        sw_q2 <= sw_q1;
    end
    wire [3:0] jtag_instruction = {2'b00, sw_q2[1], sw_q2[0]};
    wire       fault_on         = sw_q2[2];

    // ---------------- on-chip SRAM 256 x 32 (async read, sync write) ----------------
    wire [7:0]  sram_addr;
    wire [31:0] sram_write_data, sram_read_data;
    wire        sram_wren, sram_rden;

    (* ram_style = "distributed" *) reg [31:0] mem [0:255];
    always @(posedge clk)
        if (sram_wren) mem[sram_addr] <= sram_write_data;

    wire [31:0] mem_q = mem[sram_addr];
    assign sram_read_data = (fault_on && sram_addr == 8'h10) ? 32'h0000_0000 :
                            (fault_on && sram_addr == 8'h11) ? 32'hFFFF_FFFF :
                            mem_q;

    // ---------------- RTL-BIST IP core ----------------
    wire        fail, test_done, pass_led, fail_led;
    wire [7:0]  fail_addr, error_count;
    wire [3:0]  bist_state;
    wire [15:0] op_count;

    rtl_bist_top #(.AW(8), .DW(32), .ALG_MODE(ALG_MODE)) u_bist (
        .clk(clk), .reset(reset), .jtag_instruction(jtag_instruction),
        .sram_read_data(sram_read_data), .sram_addr(sram_addr),
        .sram_write_data(sram_write_data), .sram_wren(sram_wren),
        .sram_rden(sram_rden), .fail(fail), .fail_addr(fail_addr),
        .test_done(test_done), .error_count(error_count),
        .pass_led(pass_led), .fail_led(fail_led),
        .bist_state(bist_state), .op_count(op_count));

    assign led = {error_count[4:0], test_done, fail_led, pass_led};
endmodule
