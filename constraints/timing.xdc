## ============================================================================
## timing.xdc  -  top = rtl_bist_top (IP core only), any 7-series part
## Use for synthesis / implementation reports only (utilization, timing,
## power). No pin locations, so a bitstream will NOT be generated with it.
## ============================================================================
create_clock -period 20.000 -name clk [get_ports clk]     ;# 50 MHz, as in the paper

## I/O timing budget: half a clock for the external SRAM and pins
set_input_delay  -clock clk 10.000 [get_ports -filter {DIRECTION == IN && NAME != clk}]
set_output_delay -clock clk 10.000 [get_ports -filter {DIRECTION == OUT}]
