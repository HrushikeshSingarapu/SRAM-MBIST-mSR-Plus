# ModelSim / Questa: run from repository root: vsim -do scripts/run_modelsim.do
# Change CASE (0..10) to pick the Table V fault case.
set CASE 1
vlib work
vlog rtl/*.v tb/fault_sram.v tb/march_tb.v
vsim -voptargs=+acc work.march_tb +CASE=$CASE
add wave /march_tb/clk
add wave /march_tb/start_test
add wave -radix hex /march_tb/data_read
add wave /march_tb/fail
add wave -radix hex /march_tb/fail_addr
add wave -radix hex /march_tb/addr_test
add wave /march_tb/wren
add wave -radix hex /march_tb/data_write
add wave /march_tb/finish_test
add wave -radix unsigned /march_tb/state
add wave -radix unsigned /march_tb/error_count
add wave -radix unsigned /march_tb/op_count
run -all
wave zoom full
