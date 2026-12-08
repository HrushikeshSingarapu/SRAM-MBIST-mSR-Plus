# Run in the Vivado Tcl Console after opening the implemented project.
# Writes utilization, timing summary, power, and clock reports to <project>/reports/vivado_tcl
set proj   [current_project]
set outdir [file join [get_property DIRECTORY $proj] reports vivado_tcl]
file mkdir $outdir

reset_run synth_1
launch_runs impl_1 -jobs 4
wait_on_run impl_1
open_run impl_1

report_utilization    -file [file join $outdir utilization.rpt]
report_timing_summary -file [file join $outdir timing_summary.rpt]
report_power          -file [file join $outdir power.rpt]
report_clocks         -file [file join $outdir clocks.rpt]
puts "Reports written to $outdir"
