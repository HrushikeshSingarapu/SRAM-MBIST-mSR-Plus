# Self-contained Vivado 2025.1 project reconstruction script
# Usage from repository root:
#   vivado -mode batch -source vivado/create_project.tcl                    (default: ZedBoard fpga_top + zedboard.xdc)
#   vivado -mode batch -source vivado/create_project.tcl -tclargs standalone [ALG_MODE]
#     where ALG_MODE is 2 (both, default), 0 (March mSR+ only), or 1 (March mSR only)

set script_dir [file dirname [file normalize [info script]]]
set repo_root  [file normalize [file join $script_dir ..]]

set mode "fpga"
set alg_mode 2
if {[llength $argv] >= 1} {
    set mode [lindex $argv 0]
}
if {[llength $argv] >= 2} {
    set alg_mode [lindex $argv 1]
}

set build_dir [file join $repo_root vivado_build $mode]
file mkdir $build_dir

create_project sram_mbist_zedboard $build_dir -part xc7z020clg484-1 -force
set_property board_part digilentinc.com:zedboard:part0:1.1 [current_project]

# Add synthesizable RTL IP sources
add_files -fileset sources_1 [glob [file join $repo_root rtl *.v]]
add_files -fileset sources_1 [file join $repo_root fpga fpga_top.v]

# Add simulation-only sources (never synthesized)
add_files -fileset sim_1 [file join $repo_root tb fault_sram.v]
add_files -fileset sim_1 [file join $repo_root tb march_tb.v]
add_files -fileset sim_1 [file join $repo_root tb march_robustness_tb.v]
set_property used_in_synthesis false [get_files -of_objects [get_filesets sim_1]]
set_property used_in_implementation false [get_files -of_objects [get_filesets sim_1]]

# Add constraints
add_files -fileset constrs_1 [file join $repo_root constraints zedboard.xdc]
add_files -fileset constrs_1 [file join $repo_root constraints timing.xdc]

if {$mode eq "standalone"} {
    set_property is_enabled false [get_files [file join $repo_root fpga fpga_top.v]]
    set_property is_enabled false [get_files [file join $repo_root constraints zedboard.xdc]]
    set_property is_enabled true  [get_files [file join $repo_root constraints timing.xdc]]
    set_property top rtl_bist_top [get_filesets sources_1]
    set_property generic "ALG_MODE=$alg_mode" [get_filesets sources_1]
    puts "Configured standalone RTL-BIST IP build (top=rtl_bist_top, ALG_MODE=$alg_mode, XDC=timing.xdc)"
} else {
    set_property is_enabled true  [get_files [file join $repo_root fpga fpga_top.v]]
    set_property is_enabled true  [get_files [file join $repo_root constraints zedboard.xdc]]
    set_property is_enabled false [get_files [file join $repo_root constraints timing.xdc]]
    set_property top fpga_top [get_filesets sources_1]
    puts "Configured ZedBoard FPGA top build (top=fpga_top, XDC=zedboard.xdc)"
}

set_property top march_tb [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {0ns} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.xsim.more_options} -value {-testplusarg ALG=0 -testplusarg CASE=0} -objects [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
