set ecg_dir [file dirname [file normalize [info script]]]
if {[llength [current_project -quiet]]} {error "Use a fresh Vivado window for standalone mode"}
set ecg_proj [file join $ecg_dir work]
if {[file exists [file join $ecg_proj ECG_Demo.xpr]]} {
    open_project [file join $ecg_proj ECG_Demo.xpr]
} else {
    create_project ECG_Demo $ecg_proj -part xc7z020clg484-1
    add_files -fileset sources_1 -norecurse [glob -directory $ecg_dir ../rtl/*/*.v]
}
source [file join $ecg_dir add.tcl]
