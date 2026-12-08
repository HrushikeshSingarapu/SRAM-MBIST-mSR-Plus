## ============================================================================
## zedboard.xdc  -  top = fpga_top, part = xc7z020clg484-1 (ZedBoard)
## Pin numbers from the Digilent ZedBoard master XDC.
## ============================================================================

## ---- 100 MHz clock (GCLK) ----
set_property PACKAGE_PIN Y9 [get_ports clk100]
create_clock -period 10.000 -name clk100 [get_ports clk100]
## The 50 MHz BIST clock (MMCM CLKOUT0) is derived automatically by Vivado.

## ---- Reset button BTNC ----
set_property PACKAGE_PIN P16 [get_ports btn_reset]

## ---- Switches ----
set_property PACKAGE_PIN F22 [get_ports {sw_alg[0]}]   ;# SW0 = March mSR+
set_property PACKAGE_PIN G22 [get_ports {sw_alg[1]}]   ;# SW1 = March mSR
set_property PACKAGE_PIN M15 [get_ports sw_fault]      ;# SW7 = inject SAF

## ---- LEDs ----
set_property PACKAGE_PIN T22 [get_ports {led[0]}]      ;# LD0 PASS
set_property PACKAGE_PIN T21 [get_ports {led[1]}]      ;# LD1 FAIL
set_property PACKAGE_PIN U22 [get_ports {led[2]}]      ;# LD2 test_done
set_property PACKAGE_PIN U21 [get_ports {led[3]}]      ;# LD3 error_count[0]
set_property PACKAGE_PIN V22 [get_ports {led[4]}]      ;# LD4 error_count[1]
set_property PACKAGE_PIN W22 [get_ports {led[5]}]      ;# LD5 error_count[2]
set_property PACKAGE_PIN U19 [get_ports {led[6]}]      ;# LD6 error_count[3]
set_property PACKAGE_PIN U14 [get_ports {led[7]}]      ;# LD7 error_count[4]

## ---- I/O standards (same scheme as the Digilent master XDC) ----
## Bank 13 (clock) and bank 33 (LEDs) are fixed at 3.3 V on ZedBoard.
set_property IOSTANDARD LVCMOS33 [get_ports -of_objects [get_iobanks 13]]
set_property IOSTANDARD LVCMOS33 [get_ports -of_objects [get_iobanks 33]]
## Banks 34/35 (buttons, switches) follow the VADJ jumper J18.
## Default below = 1.8 V. If J18 is set to 2.5 V use LVCMOS25, if 3.3 V use LVCMOS33.
set_property IOSTANDARD LVCMOS18 [get_ports -of_objects [get_iobanks 34]]
set_property IOSTANDARD LVCMOS18 [get_ports -of_objects [get_iobanks 35]]

## ---- Async inputs: switches/button are synchronised in fpga_top ----
set_false_path -from [get_ports {btn_reset sw_alg[*] sw_fault}]
set_false_path -to   [get_ports {led[*]}]

## ---- Bitstream / power settings ----
set_property CFGBVS VCCO        [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
