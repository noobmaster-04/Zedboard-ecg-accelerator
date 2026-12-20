# Continue from the validated board project. Never reset an existing run here.
set root [file normalize [file join [file dirname [info script]] ..]]
source [file join $root scripts require_release.tcl]
set out [file join $root board]
if {![llength [get_projects -quiet]]} {
    open_project [file join $out ZedRush.xpr]
}
if {[get_property TOP [get_filesets sources_1]] ne "ecg_soc_wrapper"} {
    error "Expected board/ecg_soc_wrapper. Inspect the block design."
}
 launch_runs impl_1 -to_step write_bitstream -jobs 4
 wait_on_run impl_1
 if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Check implementation log"}
 open_run impl_1
 report_utilization -file $out/device_utilization.rpt
 report_clocks -file $out/clocks.rpt
 report_clock_interaction -file $out/clock_interaction.rpt
 report_utilization -hierarchical -file $out/area.rpt
 report_timing -delay_type max -max_paths 100 -nworst 1 -file $out/setup.rpt
 report_timing -delay_type min -max_paths 20 -file $out/hold.rpt
 report_timing_summary -report_unconstrained -file $out/timing.rpt
 puts "DSP48E1 count [llength [get_cells -hierarchical -filter {REF_NAME == DSP48E1}]]"
 report_drc -file $out/drc.rpt
 # Estimate the limiting frequency only for the 100 MHz PL clock.
 set clocks_100 {}
 foreach clk [get_clocks] {
    if {abs([get_property PERIOD $clk] - 10.0) < 0.001} {lappend clocks_100 $clk}
 }
 if {![llength $clocks_100]} {error "No 100 MHz clock. Check clocks.rpt"}
 set fp [open [file join $out timing_metrics.csv] w]
 puts $fp "clock,period_ns,setup_slack_ns,hold_slack_ns,estimated_fmax_mhz"
 set count 0
 foreach clk $clocks_100 {
    set setup [get_timing_paths -quiet -from $clk -to $clk -delay_type max -max_paths 1]
    set hold [get_timing_paths -quiet -from $clk -to $clk -delay_type min -max_paths 1]
    if {![llength $setup] || ![llength $hold]} {continue}
    set wns [get_property SLACK $setup]
    set whs [get_property SLACK $hold]
    if {![string is double -strict $wns] || $wns >= 10.0} {continue}
    puts $fp "$clk,10.0,$wns,$whs,[format %.3f [expr {1000.0/(10.0-$wns)}]]"
    incr count
 }
 close $fp
 if {!$count} {error "No timed 100 MHz paths. Inspect timing.rpt"}
 foreach delay {max min} {
    set path [get_timing_paths -delay_type $delay -max_paths 1]
    if {![llength $path]} {error "No timing paths for $delay"}
    set slack [get_property SLACK $path]
    if {![string is double -strict $slack] || $slack < 0} {error "Timing failed ($delay): $slack"}
 }
 if {[llength [get_cells -quiet -hierarchical -filter {REF_NAME =~ LD*}]]} {error "Inspect latch inference"}
 set bitfiles [glob -nocomplain -directory [get_property DIRECTORY [get_runs impl_1]] *.bit]
 if {[llength $bitfiles] != 1} {error "Expected a single board bitstream"}
 file copy -force [lindex $bitfiles 0] $out/ZedRush.bit
 set wpws [get_property STATS.WPWS [get_runs impl_1]]
 if {[string is double -strict $wpws] && $wpws < 0} {error "Negative pulse width slack"}
 write_hw_platform -fixed -include_bit -force -file $out/ZedRush.xsa
