# This is a release-specific build. Do not silently use another Vivado on PATH.
set release [version -short]
if {![regexp {^2026\.1([.[:space:]]|$)} $release]} {
    error "Expected Vivado 2026.1, found $release. Start the 2026.1 command prompt."
}
set target_part xc7z020clg484-1
if {[llength [get_parts -quiet $target_part]] != 1} {
    error "Install Zynq-7000 device support for $target_part and restart Vivado."
}
puts "RELEASE_OK $release / $target_part"
