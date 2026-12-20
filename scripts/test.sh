#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
root=$PWD
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp mem/*.mem sim/*.mem sim/*.dat "$tmp"
cd "$tmp"
if [ "$#" -eq 0 ];then set -- adder subtractor dsp48_lane fir lpf hpf module_1 derivative squarer module_2 module_3 morphology rhythm_classifier module_5 module_4 history_audit ecg_accelerator_top;fi
for t in "$@";do
  iverilog -g2005 -s tb_$t -o sim "${DSP_MODEL:-$root/models/dsp_sim.v}" "$root"/rtl/*.v "$root"/rtl/*/*.v "$root"/sim/tb_$t.v
  vvp sim > "$root/results/$t.log" || { cat "$root/results/$t.log";exit 1; }
  grep PASS "$root/results/$t.log"
done
