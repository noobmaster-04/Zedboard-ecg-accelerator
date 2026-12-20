# Source from the Vivado GUI with the V4 project open.
namespace eval ecgshow {
    variable dir [file dirname [file normalize [info script]]]
    variable fs ecg_review
}
proc ecg_install {} {
    set dir $::ecgshow::dir
    set fs $::ecgshow::fs
    if {![llength [current_project -quiet]]} {error "Open your project or source standalone.tcl in a fresh Vivado window"}
    if {![llength [get_filesets -quiet $fs]]} {create_fileset -simset $fs}
    set obj [get_filesets $fs]
    set_property SOURCE_SET sources_1 $obj
    foreach path [glob -directory $dir *.v *.mem] {
        set leaf [file tail $path]
        if {$leaf in {lp.mem hp.mem}} {
            if {[llength [get_files -quiet -of_objects [get_filesets sources_1] */$leaf]]} {continue}
        }
        if {![llength [get_files -quiet -of_objects $obj $path]]} {
            add_files -norecurse -fileset $fs $path
        }
    }
    current_fileset -simset $obj
    set_property top tb_hex_m1 $obj
    set_property xsim.simulate.runtime 0ns $obj
    update_compile_order -fileset $fs
    puts "ECG ready. Type ecg_all or ecg_run 1 through ecg_run 5"
}
proc ecg_run {i} {
    if {$i ni {1 2 3 4 5}} {error "Use ecg_run 1 through ecg_run 5"}
    set fs $::ecgshow::fs
    catch {close_sim}
    set top tb_hex_m$i
    set_property top $top [get_filesets $fs]
    update_compile_order -fileset $fs
    launch_simulation -simset $fs -mode behavioral
    set scope /$top
    if {$i >= 4} {append scope /test}
    set signals {clk rst check_row python_value rtl_value checks passed}
    switch $i {
        1 {lappend signals din dout out_valid out_ready rx}
        2 {lappend signals hp captured_d ref_d sq ref_sq valid}
        3 {lappend signals sq ref_e energy}
        4 {lappend signals start which idx commit c r}
        5 {lappend signals done refined expected_r span rr expected_rr label expected_label}
    }
    catch {create_wave_config}
    foreach name $signals {catch {add_wave $scope/$name}}
    run all
    set ok [get_value -radix bin $scope/passed]
    set n [get_value -radix unsigned $scope/checks]
    if {$ok ne "1" || $n != ($i < 4 ? 4096 : 26)} {error "M$i incomplete. Check console and simulation memories"}
    puts "VERIFIED M$i | $n checks | 0 mismatches"
    return $n
}
proc ecg_all {} {
    set failed {}
    foreach i {1 2 3 4 5} {
        if {[catch {ecg_run $i} reason]} {
            puts "FAILED M$i | $reason"
            lappend failed $i
        }
    }
    if {[llength $failed]} {error "Inspect these modules individually with ecg_run: $failed"}
    puts "ECG PASS | 5 modules | 12340 checks"
}
ecg_install
