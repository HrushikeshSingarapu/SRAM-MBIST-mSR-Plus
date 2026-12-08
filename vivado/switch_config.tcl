# Switch active Vivado configuration inside the opened project:
#   source vivado/switch_config.tcl         ;# toggles/sets fpga (default)
#   set cfg standalone; set alg_mode 0; source vivado/switch_config.tcl

if {![info exists cfg]} { set cfg "fpga" }
if {![info exists alg_mode]} { set alg_mode 2 }

set repo_root [get_property DIRECTORY [current_project]]

if {$cfg eq "standalone"} {
    set_property is_enabled false [get_files [file join $repo_root fpga fpga_top.v]]
    set_property is_enabled false [get_files [file join $repo_root constraints zedboard.xdc]]
    set_property is_enabled true  [get_files [file join $repo_root constraints timing.xdc]]
    set_property top rtl_bist_top [get_filesets sources_1]
    set_property generic "ALG_MODE=$alg_mode" [get_filesets sources_1]
    puts "Switched to standalone RTL-BIST IP (top=rtl_bist_top, ALG_MODE=$alg_mode, timing.xdc)"
} else {
    set_property is_enabled true  [get_files [file join $repo_root fpga fpga_top.v]]
    set_property is_enabled true  [get_files [file join $repo_root constraints zedboard.xdc]]
    set_property is_enabled false [get_files [file join $repo_root constraints timing.xdc]]
    set_property top fpga_top [get_filesets sources_1]
    set_property generic "" [get_filesets sources_1]
    puts "Switched to ZedBoard FPGA wrapper (top=fpga_top, zedboard.xdc)"
}
update_compile_order -fileset sources_1
