set root [file normalize [file join [file dirname [info script]] ..]]
source [file join $root scripts require_release.tcl]
set dest [file join $root native]
if {[file exists $dest]} {error "native folder exists. Open its ECG.xpr or extract a fresh copy."}
create_project ECG $dest -part $target_part
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
add_files -norecurse [concat [glob $root/rtl/*.v] [glob $root/rtl/*/*.v] [glob $root/mem/*.mem]]
add_files -fileset constrs_1 -norecurse $root/constraints/clock.xdc
add_files -fileset sim_1 -norecurse [concat [glob $root/sim/*.v] [glob $root/sim/*.mem] [glob $root/sim/*.dat]]
set_property top ecg_accelerator_top [get_filesets sources_1]
set_property top tb_ecg_accelerator_top [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "Created $dest/ECG.xpr"
