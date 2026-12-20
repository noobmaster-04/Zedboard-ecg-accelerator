VIVADO 2026.1 | V4 behavioral review
Keep this folder inside the repository at C:/zedrush-ecg/verification. Close any open simulation before starting.
In your existing V4 project (sources_1 contains module_1 through module_5 and dependencies) use
source C:/zedrush-ecg/verification/add.tcl
Or in a fresh Vivado GUI with no project open use
source C:/zedrush-ecg/verification/standalone.tcl
This second route builds a separate project from the bundled V4 RTL.
Use only one route. Both register ecg_review under Simulation Sources.
ecg_all
ecg_run 1
The first command runs all five sequentially. Only the last wave stays open.
Change 1 to 2, 3, 4 or 5 to open that bench again. Commands close the current simulation.
Re-source add.tcl after reopening the project. Change active simulation set back to sim_1 when finished.
Manual fallback: in a blank ZedBoard RTL project add rtl subfolder recursively as Design Sources, all six loose .v and all .mem files as Simulation Sources. Use XSim. Select tb_hex_m1 as Simulation Top, Run Behavioral Simulation, then type run all. Repeat with tb_hex_m2 through tb_hex_m5. hex_feedback.v is shared by M4/M5.
The two FIR coefficient .mem files must be available to XSim. Avoid duplicate lp.mem or hp.mem in existing design sources. Keep all files in place.
View check_row in unsigned decimal and python_value/rtl_value in hex. Look at MATCH timestamps. These registers hold the last checked word. passed rises after all checks. Output files mN_actual.hex go to the XSim working directory.
M1 signed 18-bit FIR. M2 packs derivative[17:0] above square[35:0]. M3 unsigned 42-bit energy. Rows 840,848,856.
M4 request rows 0,2,4 show candidate index. M5 row 0 shows refined index above width (16 bits). Rows 3 and 21 show RR above label (4 bits). M4 and M5 replay the other stage from the reference. Extra fields are checked by the benches. Count includes 13 requests and 13 commits in each backend.
The .mem vectors are hex from V4 Python, 4096 fixture samples. Reference log is Icarus only. Behavioral checks do not measure board speed or annotation accuracy.
