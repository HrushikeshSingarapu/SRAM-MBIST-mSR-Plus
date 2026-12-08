## ============================================================================
## timing.xdc  -  Standalone IP Evaluation (top = rtl_bist_top, xc7z020clg484-1)
## Target frequency: 50 MHz (20.000 ns period), matching reference paper.
##
## NOTE ON MISSING EXTERNAL SRAM DATASHEET & PROVISIONAL ASSUMPTIONS:
##   rtl_bist_top is an on-chip MBIST IP core expecting a 0-cycle (same-cycle)
##   asynchronous-read SRAM interface (fault_sram.v in sim; distributed LUT-RAM
##   in fpga/fpga_top.v). No discrete external SRAM part datasheet is specified
##   in the project sources, so external I/O delays below are explicitly marked
##   as PROVISIONAL interface assumptions rather than measured silicon specs.
##
## Original XDC issue (preserved in reports/standalone_ip/):
##   A blanket 10.000 ns input + 10.000 ns output delay left -0.035 ns internal
##   budget on combinational sram_read_data -> data_comp -> fail (-8.815 ns WNS)
##   and exceeded clock-insertion + OBUF Tco on sram_write_data (-3.613 ns WNS).
## ============================================================================

## 1. Clock definition (50 MHz nominal, provisional 100 ps RMS input jitter)
create_clock -period 20.000 -name clk [get_ports clk]
set_input_jitter [get_clocks clk] 0.100

## 2. SRAM read-data inputs (PROVISIONAL fast/integrated SRAM read return)
##    sram_read_data must arrive early enough for fault_log capture AND
##    combinational data_comp -> fail within one 20 ns cycle.
##    Note: On a slow discrete off-chip async SRAM (tAA >= 10 ns), combinational
##    fail monitoring off-chip cannot close 20 ns through IBUF+OBUF (~8.8 ns);
##    integrate rtl_bist_top on-chip beside the SRAM (as in fpga_top.v).
set_input_delay  -clock clk -max 6.000 [get_ports {sram_read_data[*]}]
set_input_delay  -clock clk -min 2.000 [get_ports {sram_read_data[*]}]

## 3. BIST control inputs (PROVISIONAL synchronous host/JTAG TAP interface)
set_input_delay  -clock clk -max 4.000 [get_ports {jtag_instruction[*]}]
set_input_delay  -clock clk -min 2.000 [get_ports {jtag_instruction[*]}]

## 4. Reset input (async active-high assertion, sync recovery checked — NO false path)
set_input_delay  -clock clk -max 4.000 [get_ports reset]
set_input_delay  -clock clk -min 2.000 [get_ports reset]

## 5. SRAM address & write-data outputs (PROVISIONAL downstream setup/PCB budget)
set_output_delay -clock clk -max 4.000 [get_ports {sram_addr[*] sram_write_data[*]}]
set_output_delay -clock clk -min 0.000 [get_ports {sram_addr[*] sram_write_data[*]}]

## 6. SRAM control outputs (PROVISIONAL write/read enable setup budget)
set_output_delay -clock clk -max 4.000 [get_ports {sram_wren sram_rden}]
set_output_delay -clock clk -min 0.000 [get_ports {sram_wren sram_rden}]

## 7. Status & diagnostic outputs (PROVISIONAL monitor/controller setup budget)
set_output_delay -clock clk -max 4.000 [get_ports {fail fail_addr[*] test_done error_count[*] pass_led fail_led bist_state[*] op_count[*]}]
set_output_delay -clock clk -min 0.000 [get_ports {fail fail_addr[*] test_done error_count[*] pass_led fail_led bist_state[*] op_count[*]}]
