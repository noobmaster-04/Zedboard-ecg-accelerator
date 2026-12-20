# Run in a fresh Vivado session. -tclargs build also runs implementation.
set root [file normalize [file join [file dirname [info script]] ..]]
source [file join $root scripts require_release.tcl]
set out $root/board
set boards [get_board_parts -quiet *:zedboard:part0:*]
if {![llength $boards]} {error "Install ZedBoard board files in Vivado (Board Store), restart and retry."}
if {[file exists $out]} {error "Use a fresh extraction or reopen board/ZedRush.xpr"}
create_project ZedRush $out -part $target_part
set_property board_part [lindex [lsort -dictionary $boards] end] [current_project]
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
add_files -norecurse [concat [glob $root/rtl/*.v] [glob $root/rtl/*/*.v] [glob $root/mem/*.mem]]
set_property top ecg_accelerator_top [get_filesets sources_1]
update_compile_order -fileset sources_1
create_bd_design ecg_soc
proc block {name type props} {
 set ip [lindex [lsort -dictionary [get_ipdefs xilinx.com:ip:${type}:*]] end]
 if {$ip eq ""} {error "Missing IP $type"}
 set obj [create_bd_cell -type ip -vlnv $ip $name]
 if {[llength $props]} {set_property -dict $props $obj}
}
proc bus {a b} {connect_bd_intf_net [get_bd_intf_pins $a] [get_bd_intf_pins $b]}
proc fan {src targets} {
 foreach t $targets {connect_bd_net [get_bd_pins $src] [get_bd_pins $t]}
}
block ps processing_system7 {}
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 -config {make_external "FIXED_IO, DDR" apply_board_preset "1" Master "Disable" Slave "Disable"} [get_bd_cells ps]
set_property -dict [list CONFIG.PCW_USE_M_AXI_GP0 1 CONFIG.PCW_USE_S_AXI_HP0 1 CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ 100] [get_bd_cells ps]
block dma axi_dma {CONFIG.c_include_sg 0 CONFIG.c_sg_length_width 23 CONFIG.c_m_axi_mm2s_data_width 32 CONFIG.c_m_axis_mm2s_tdata_width 32 CONFIG.c_m_axi_s2mm_data_width 32 CONFIG.c_s_axis_s2mm_tdata_width 32}
block ctrl smartconnect {CONFIG.NUM_SI 1 CONFIG.NUM_MI 1}
block data smartconnect {CONFIG.NUM_SI 2 CONFIG.NUM_MI 1}
block rst proc_sys_reset {CONFIG.C_EXT_RESET_HIGH 0}
block locked xlconstant {CONFIG.CONST_VAL 1 CONFIG.CONST_WIDTH 1}
create_bd_cell -type module -reference ecg_accelerator_top ecg
bus ps/M_AXI_GP0 ctrl/S00_AXI
bus ctrl/M00_AXI dma/S_AXI_LITE
bus dma/M_AXI_MM2S data/S00_AXI
bus dma/M_AXI_S2MM data/S01_AXI
bus data/M00_AXI ps/S_AXI_HP0
bus dma/M_AXIS_MM2S ecg/S_AXIS
bus ecg/M_AXIS dma/S_AXIS_S2MM
fan ps/FCLK_CLK0 {ps/M_AXI_GP0_ACLK ps/S_AXI_HP0_ACLK ctrl/aclk data/aclk dma/s_axi_lite_aclk dma/m_axi_mm2s_aclk dma/m_axi_s2mm_aclk ecg/aclk rst/slowest_sync_clk}
fan locked/dout rst/dcm_locked
fan ps/FCLK_RESET0_N rst/ext_reset_in
fan rst/peripheral_aresetn {dma/axi_resetn ecg/aresetn ctrl/aresetn data/aresetn}
assign_bd_address
validate_bd_design
save_bd_design
# Preserve review evidence from the actual addresses assigned to this design.
set mapfile [open [file join $out address_map.txt] w]
foreach seg [get_bd_addr_segs -of_objects [get_bd_addr_spaces]] {
    puts $mapfile "$seg [get_property OFFSET $seg] [get_property RANGE $seg]"
}
close $mapfile
write_bd_tcl -force [file join $out exported_soc.tcl]
set bd [get_files ecg_soc.bd]
generate_target all $bd
add_files -norecurse [make_wrapper -files $bd -top]
set_property top ecg_soc_wrapper [get_filesets sources_1]
update_compile_order -fileset sources_1
if {[info exists argv] && [lsearch -exact $argv build]>=0} {
    source [file join $root scripts implement_soc.tcl]
}
