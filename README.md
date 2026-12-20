# ECG processing on a ZedBoard

We built this for problem 3 at Zed Rush 2026. The question was how much time a Cortex-A9 could save by handing a complete ECG processing chain to the FPGA. On a 650,000-sample recording, the ARM took **20.475 s**. The same board finished the accelerated processing interval in **466.26 ms**, including DMA.

One detail mattered more than we expected. By the time the detector finds a peak in the integrated signal, the original QRS complex has already passed. We keep a 512-sample history of the raw input so the final stage can go back, refine the R position and estimate the width.

## Try it without the board

From the repository root, run these commands with Python 3:

```sh
python -m pip install -r requirements.txt
python reference/check.py
python demo/serve.py
```

The check runs the fixed-point model on three short inputs and compares each event with a saved UART capture. It also checks the five archived RTL output files. It takes a few seconds and does not launch a simulator.

The last command opens the dashboard on localhost. Choose **Open capture**, load [pvc.log](demo/board_events/pvc.log), and pause near 11.98 s. The premature beat at sample 4313 has an RR interval of 163 samples after a run of 290-sample intervals. During this replay, the markers come from the board log and the curves come from reference data. Press `Ctrl+C` to stop the server.

## What runs where

The ARM reads the file into DDR3, sets up AXI DMA, and sends the results over UART. GP0 carries register accesses. Both DMA channels reach DDR3 through HP0. The [Verilog top](rtl/ecg_accelerator_top.v) takes a signed 16-bit sample in a 32-bit stream word.

* **M1** ([rtl/m1/module_1.v](rtl/m1/module_1.v)): Two symmetric FIR filters target 5–15 Hz. The low-pass filter uses two MAC lanes and the high-pass filter uses four.
* **M2** ([rtl/m2/module_2.v](rtl/m2/module_2.v)): A five-point derivative followed by a square uses the seventh DSP48E1.
* **M3** ([rtl/m3/module_3.v](rtl/m3/module_3.v)): A rolling sum covers 54 samples, or 150 ms at 360 Hz.
* **M4** ([rtl/m4/module_4.v](rtl/m4/module_4.v)): Adaptive thresholds, a refractory interval, and search-back select candidate peaks.
* **M5** ([rtl/m5/module_5.v](rtl/m5/module_5.v)): Raw ECG morphology refines each candidate. Only accepted beats update the classifier.

The detector adapts the [Pan–Tompkins algorithm](https://doi.org/10.1109/TBME.1985.325532) to 360 Hz. Rhythm labels use RR history and QRS width. The classifier can leave a beat unclassified while it fills its history or when width estimation fails.

## Board measurements

* **Full recording** (650,000 samples): ARM median 20,474.98 ms, PL counter 377.90 ms, ARM + DMA + PL 466.26 ms, speedup with DMA 43.91×.
* **Fast** (4,200 samples): ARM median 132.392 ms, PL counter 2.475 ms, ARM + DMA + PL 3.475 ms, speedup with DMA 38.10×.
* **Slow** (6,912 samples): ARM median 216.648 ms, PL counter 3.960 ms, ARM + DMA + PL 5.103 ms, speedup with DMA 42.45×.
* **PVC test** (5,280 samples): ARM median 165.915 ms, PL counter 3.064 ms, ARM + DMA + PL 4.120 ms, speedup with DMA 40.27×.

We used the median of three standalone ARM runs and one accelerated run per case. SD reads and UART printing fall outside the timed region. The PL counter runs inside the accelerated test. The 88.36 ms difference on the full recording includes CPU and transfer overhead. The compiler flags for the final binaries still need confirmation, so these figures apply to the recorded builds.

![Processing times, throughput and timing closure](plots/Timing.png)

At 100 MHz, the routed SoC used 7,363 LUTs, 11,436 flip-flops, 4.5 BRAM tiles, and 7 DSP slices. Setup slack was +1.120 ns and hold slack was +0.027 ns. The maximum clock in the figure is an estimate from setup slack. See [implementation data](results/implementation.csv) and [board timings](results/Board_timings.csv).

## What the tests establish

The three synthetic cases produced 51 matching events, including 30 warm-up events. We compare the R index, RR interval, width, and class. The PL and integrated columns show the same decisions at different points in the data path.

![Beat counts from the synthetic tests and the full board recording](plots/Classification.png)

The full ARM and integrated runs each reported 2,198 normal and 72 unclassified beats. The archived full-record software checksum differed, so we report the annotation study separately. On [six MIT-BIH records](results/annotations.csv), the software reference reached 99.56% R-peak sensitivity and 98.88% precision with a ±54-sample matching window. PVC candidate recall was 49.36%. This is a recorded-signal engineering prototype. We have not validated it for diagnosis or live patient monitoring.

## Rebuild on the ZedBoard

1. Install Vivado and Vitis 2026.1 with Zynq-7000 support and the ZedBoard board definition. The target part is `xc7z020clg484-1`.
2. From a Vivado command prompt at the repository root, run the command below once in a fresh checkout. It creates the block design, wrapper, bitstream, and hardware handoff. For an existing project, reopen `board/ZedRush.xpr`.
3. In Vitis, create a standalone platform from `board/ZedRush.xsa` for `ps7_cortexa9_0`. Enable `xiltimer` and `xilffs` for the SD tests. Confirm the platform exports the AXI DMA driver.
4. Create a separate empty C application for each source folder below. Copy the files from one folder into that application's `src` directory and keep its generated linker script.
5. Connect JTAG and USB-UART at 115200 baud, 8N1. Reprogram the PL before starting a new recording. Keep its state between DMA chunks of the same recording.

```sh
vivado -mode batch -source scripts/build_soc.tcl -tclargs build
```

* **Accelerated benchmark** ([firmware/accelerated](firmware/accelerated)): Set `ECG_TEST_CASE` in `ecg_cases.h` to `1` for fast, `2` for slow, `3` for PVC, or `0` for SD.
* **ARM benchmark** ([firmware/ps_only](firmware/ps_only)): Embedded cases followed by `ECG.BIN` on the SD card.
* **Interactive demo** ([demo/firmware](demo/firmware)): The browser sends a case ID. See the [demo instructions](demo/README.txt).

The benchmark transfers up to 4,096 samples per chunk. The interactive demo uses 360. A full SD file holds signed little-endian 16-bit samples with no header. The original full SD recording is excluded from this repository. The short fixtures are included.

## Simulation and plots

In a fresh Vivado Tcl console, change to the repo root and run the following to open M1. Replace `1` with another stage number in a separate session if Windows holds the simulation log open.

```tcl
source verification/standalone.tcl
ecg_run 1
```

On Linux with Icarus Verilog installed, run `bash scripts/test.sh` for the separate RTL regression. Regenerate the charts with `python plots/plot_results.py`. The raw measurements are in [results](results).

## Credits

The recording excerpts and derived test fixtures use the [MIT-BIH Arrhythmia Database v1.0.0](https://physionet.org/content/mitdb/1.0.0/) by George Moody and Roger Mark, available under the [Open Data Commons Attribution License 1.0](https://opendatacommons.org/licenses/by/1-0/). The simulation model in [models/dsp_sim.v](models/dsp_sim.v) retains the Yosys copyright and permission notice.