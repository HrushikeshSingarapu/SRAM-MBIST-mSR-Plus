# SRAM MBIST IP Core — Optimized March mSR+ vs. March mSR

**Project Title:** Enhancing Memory BIST with an Optimized RTL-BIST IP Core using the March mSR+ Algorithm  
**Target Memory:** Configurable Single-Port SRAM (`AW=8`, `DW=32`, `256 x 32` words)  
**Target FPGA:** Xilinx Zynq-7000 SoC (`xc7z020clg484-1` — Digilent ZedBoard)  
**Tools:** Vivado 2025.1, Icarus Verilog (`iverilog`/`vvp`), ModelSim/Questa, Python 3

---

## 1. Overview & Motivation

Modern System-on-Chip (SoC) architectures dedicate a large fraction of silicon area to embedded SRAM, making memories one of the primary sources of manufacturing defects. External ATE testing cannot easily access deeply buried on-chip arrays at speed, so Memory Built-In Self-Test (MBIST) is used to generate test sequences and check responses directly on chip.

This project presents a clean Verilog-2001 RTL re-implementation and independent verification of the **RTL-BIST IP core** proposed by Lin, Chiang, and Wang (IEEE TVLSI, Sept. 2025), supporting both the baseline **March mSR** (`13N`, 6 steps) and the enhanced **March mSR+** (`22N`, 13 steps) algorithms in a single parameterizable controller. Every functional claim was cross-checked using:

1. An independent **Python golden reference model** ([model/golden.py](model/golden.py)).
2. Cycle-accurate **Verilog simulation** ([tb/march_tb.v](tb/march_tb.v)) against a behavioral **fault-injection SRAM** ([tb/fault_sram.v](tb/fault_sram.v)).
3. **Vivado 2025.1** synthesis, implementation, timing, and SAIF-driven power analysis on the Zynq-7000 (`xc7z020clg484-1`).

---

## 2. March mSR & March mSR+ Algorithms

Each March element traverses every word address (`0x00 -> 0xFF` ascending `up`, or `0xFF -> 0x00` descending `down`), executing one read or write per clock cycle (`20 ns` period at `50 MHz`).

| Step | March mSR (`13N`, 6 steps) | March mSR+ (`22N`, 13 steps) |
|---|---|---|
| `S0` | `up(w0)` | `up(w0)` |
| `S1` | `up(w1, r1, w0)` | `up(w1)` |
| `S2` | `up(r0, r0)` | `up(r1, w0)` |
| `S3` | `up(w1)` | `up(r0)` |
| `S4` | `down(r1, w0, r0, w1)` | `up(r0)` |
| `S5` | `down(r1, r1)` | `up(r0, w1)` |
| `S6` | — | `up(r1, w1)` |
| `S7` | — | `up(r1, w0, w1)` |
| `S8` | — | `down(r1, w0)` |
| `S9` | — | `down(r0, w1)` |
| `S10` | — | `down(r1)` |
| `S11` | — | `down(r1)` |
| `S12` | — | `down(r1, w0, r0)` |
| **Total Ops (`N=256`)** | **3,328 ops** (3,329 cycles) | **5,632 ops** (5,633 cycles) |
| **Test Window @ 50 MHz** | **66.56 µs** (66.58 µs total) | **112.64 µs** (112.66 µs total) |

**Why March mSR+ improves detection:** Back-to-back read sequences (`S3`/`S4` ascending and `S10`/`S11` descending), bidirectional read-then-write sequences (`S5`, `S8`, `S9`), and single write transitions expose destructive-read coupling faults (`CFdrd`) and write-disturb faults (`WDF`) that are masked in `March mSR`.

---

## 3. MBIST Architecture & RTL Modules

<p align="center">
  <img src="docs/evidence/rtl_bist_architecture.svg" alt="RTL-BIST IP Core Block Diagram" width="880"/>
</p>

| Module | File | Role |
|---|---|---|
| Top IP Core | [`rtl/rtl_bist_top.v`](rtl/rtl_bist_top.v) | Connects all 8 functional blocks; parameterizable `AW=8`, `DW=32`, `ALG_MODE` |
| Test Mode Control | [`rtl/test_mode_ctrl.v`](rtl/test_mode_ctrl.v) | Decodes `jtag_instruction[3:0]` (`4'h0` normal, `4'h1` mSR+, `4'h2` mSR) and emits 1-cycle `test_start` |
| BIST Controller | [`rtl/bist_ctrl.v`](rtl/bist_ctrl.v) | Shared FSM + combinational step ROM (`S0..S5` / `S0..S12`), 1 memory operation per cycle |
| Address Generator | [`rtl/addr_gen.v`](rtl/addr_gen.v) | Up/down address counter (`0x00` to `0xFF`) with `addr_last` terminal flag |
| Pattern Generator | [`rtl/pattern_gen.v`](rtl/pattern_gen.v) | Replicates `op_val` across `DW` bits (`0x00000000` / `0xFFFFFFFF`) for write & expected read |
| Data Comparator | [`rtl/data_comp.v`](rtl/data_comp.v) | Combinational read comparator flagging `fail` (`compare_error`) on active `sram_rden` |
| Fault Logger | [`rtl/fault_log.v`](rtl/fault_log.v) | Saturating 8-bit `error_count` (`0..255`), latches `fail_addr` (`0xFF` = none) & `fail_type` |
| Status Monitor | [`rtl/status_mon.v`](rtl/status_mon.v) | Registers `last_addr` and counts memory accesses in `op_count[15:0]` |
| Pass/Fail Indicator | [`rtl/pass_fail.v`](rtl/pass_fail.v) | Drives `pass_led` and `fail_led` once `test_done` asserts |

### Supported Configurations (`ALG_MODE` vs. `+ALG`)

- **Build-time parameter `ALG_MODE`** (on [`rtl/rtl_bist_top.v`](rtl/rtl_bist_top.v)):
  - `ALG_MODE = 2` *(default)*: Synthesizes both step tables; algorithm is selected at runtime via `jtag_instruction` (`4'h1` = mSR+, `4'h2` = mSR).
  - `ALG_MODE = 0`: Retains only **March mSR+** step logic in synthesis (used for isolated power/area profiling).
  - `ALG_MODE = 1`: Retains only **March mSR** step logic in synthesis (used for isolated power/area profiling).
- **Simulation plusarg `+ALG`** (on [`tb/march_tb.v`](tb/march_tb.v)):
  - `+ALG=0` drives `jtag_instruction = 4'h1` (**March mSR+**).
  - `+ALG=1` drives `jtag_instruction = 4'h2` (**March mSR**).

---

## 4. Fault Models & Behavioral Verification Methodology

> **Important Scope Note:** Simulation verification injects functional fault behaviors into a **behavioral Verilog SRAM model** ([`tb/fault_sram.v`](tb/fault_sram.v), `256 x 32`, `NF = 8` fault entries per case). These results validate algorithmic detection across the modeled fault table (`CASE 0..10` and `35` isolated fault primitives), not physical silicon defects or an exhaustive memory fault universe.

| `+CASE` | Fault Model | Behavioral Injection in `tb/fault_sram.v` | `mSR+` Errors (`ALG=0`) | `mSR` Errors (`ALG=1`) |
|---:|---|---|---:|---:|
| `0` | Fault-Free (`NONE`) | No fault injected | `0` (**PASS**) | `0` (**PASS**) |
| `1` | Stuck-At Fault (`SAF`) | `0x10` SA0, `0x11` SA1 | `12` (`first_fail=0x10`) | `7` (`first_fail=0x10`) |
| `2` | Transition Fault (`TF`) | `0x08` fails `0->1`, `0x07` fails `1->0` | `12` (`first_fail=0x08`) | `7` (`first_fail=0x08`) |
| `3` | Idempotent Coupling (`CFid`) | 4 pairs (`0x06->0x07`, `0x09->0x08`, `0x10->0x11`, `0x13->0x12`) | `11` (`first_fail=0x08`) | `5` (`first_fail=0x12`) |
| `4` | Read-Destructive Coupling (`CFdrd`) | 8 aggressor-victim pairs in `0x10..0x24` | **`25`** (`first_fail=0x1d`) | `12` (`first_fail=0x11`) |
| `5` | Inversion Coupling (`CFin`) | 2 pairs (`0x05->0x08`, `0x12->0x09`) | `9` (`first_fail=0x09`) | `5` (`first_fail=0x09`) |
| `6` | `RDF` & `DRDF` | `0x08` (RDF), `0x09` (DRDF) | `12` (`first_fail=0x08`) | `7` (`first_fail=0x08`) |
| `7` | Incorrect Read Fault (`IRF`) | `0x0A`, `0x0B` | `24` (`first_fail=0x0a`) | `14` (`first_fail=0x0a`) |
| `8` | Transition Coupling (`CFtr`) | 4 pairs (8 directional blocks across `0x05..0x26`) | `21` (`first_fail=0x09`) | `7` (`first_fail=0x08`) |
| `9` | Write-Disturb Coupling (`CFwd`) | 4 pairs (`0x05->0x08`, `0x12->0x09`, `0x1F->0x21`, `0x26->0x23`) | `6` (`first_fail=0x08`) | `5` (`first_fail=0x23`) |
| `10` | Write-Disturb Fault (`WDF`) | Write transition on `0x0B` flips `0x0A` & `0x0C` | `14` (`first_fail=0x0a`) | `1` (`first_fail=0x0a`) |
| **Total Failing Reads (`CASE 1..10`)** | | **Python golden model = identical `146` (`mSR+`)** | **`146`** | **`70`** |

### Single-Primitive Detection Sweep (`+PRIM=k` & `golden.py`)

When isolating each coupling primitive individually across our `35`-primitive fault set (`tb/fault_sram.v` & `model/golden.py`):
- **March mSR+:** **`35 / 35` detected** (`CFdrd: 8/8`, `CFtr: 8/8`, `CFwd: 4/4`, plus all 15 remaining primitives).
- **March mSR:** **`31 / 35` detected** (`CFtr: 8/8`, `CFdrd: 6/8`, `CFwd: 3/4`, plus misses `CFid` `0x10->0x11` and half of `WDF` in single-fault mode).

<p align="center">
  <img src="docs/evidence/tableV_ours.png" alt="Summary of March mSR+ Simulation Verification Results" width="760"/>
</p>

### Visual Evidence Included in `docs/`

- **Rendered waveform figures:** [`docs/waveforms/fig13_no_fault.png`](docs/waveforms/fig13_no_fault.png) through [`docs/waveforms/fig23_wdf.png`](docs/waveforms/fig23_wdf.png) (full-run + zoomed first-fail panels from `march_tb` VCDs).
- **Vivado XSim GUI screenshots & logs:** [`docs/screenshots/`](docs/screenshots) (all 11 `mSR+` fault case waveforms/logs plus side-by-side `mSR` vs `mSR+` `SAF` and `CFdrd` victim captures showing `0x12` & `0x19` missed by `mSR`).
- **Vivado Simulation Command Workbook:** [`docs/implementation_results/msr_vs_msrplus_run_commands.xlsx`](docs/implementation_results/msr_vs_msrplus_run_commands.xlsx) (interactive Tcl commands for `CASE 0..10`, `ALG=1` vs `ALG=0`).

---

## 5. FPGA Implementation Results (`XC7Z020CLG484-1`)

Two separate Vivado 2025.1 configurations are supported and **kept strictly separate** below because `fpga_top` instantiates an MMCM + on-chip distributed RAM and exposes only LED/switch pins, whereas standalone `rtl_bist_top` exposes all `120` external test/memory bus pins directly.

### Configuration A (Default): ZedBoard FPGA Wrapper (`fpga/fpga_top.v` + `constraints/zedboard.xdc`)

- Converts `100 MHz` board clock (`Y9`) to `50 MHz` via `MMCME2_BASE`, instantiates `rtl_bist_top` (`ALG_MODE=2`, runtime-selectable `SW0`/`SW1`) and a `256 x 32` distributed-RAM array with optional `SW7` SAF fault injection (`0x10` SA0, `0x11` SA1).
- Pinout (`constraints/zedboard.xdc`): `SW0=F22` (`mSR+`), `SW1=G22` (`mSR`), `SW7=M15` (SAF fault inject), `BTNC=P16` (reset), `LD0=T22` (`PASS`), `LD1=T21` (`FAIL`), `LD2=U22` (`DONE`), `LD7..LD3` (`error_count[4:0]`).
- **Routed Vivado 2025.1 Results ([`reports/fpga/`](reports/fpga)):**
  - **Utilization:** `76` Slice LUTs (`72` logic, `4` distributed RAM — `0.14%`), `35` Slice Registers (`0.03%`), `5` `CARRY4`, `2` `F7` Muxes, `1` `F8` Mux, `13` Bonded IOB (`6.50%`), `0` BRAM, `0` DSP. *(Note: lower LUT/FF count than standalone `rtl_bist_top` because unused debug buses `op_count`, `fail_addr`, `bist_state`, and upper `error_count` bits are trimmed by synthesis inside `fpga_top`.)*
  - **Timing (`fpga_top_timing_summary_routed.rpt`):** **Timing constraints MET** — `WNS = +13.421 ns`, `TNS = 0.000 ns` (`0` failing endpoints of 119), `WHS = +0.107 ns`, `WPWS = 3.000 ns` (`clk100`) / `8.750 ns` (`clk50_unbuf`).
  - **Estimated Power (`fpga_top_power_routed.rpt`, vectorless, Low confidence):** `0.215 W` total (`0.108 W` dynamic including `0.106 W` `MMCME2_BASE` + `0.001 W` I/O + `<0.001 W` slice logic/clocks/signals; `0.107 W` static).

<p align="center">
  <img src="docs/evidence/zedboard_platform.jpg" alt="Digilent ZedBoard Zynq-7000 Target Hardware Platform" width="520"/>
</p>

> *Note on hardware evidence:* The image above documents the Digilent ZedBoard (`XC7Z020CLG484-1`) target board; `reports/fpga/` contains post-route Vivado 2025.1 implementation reports for `fpga_top`, while no powered on-board LED photograph or `.bit` bitstream is stored in this repository.

### Configuration B: Standalone IP Core Evaluation (`rtl/rtl_bist_top.v` + `constraints/timing.xdc`)

Saved standalone IP reports ([`reports/standalone_ip/`](reports/standalone_ip) & [`reports/power/`](reports/power)) evaluate `rtl_bist_top` directly at `50 MHz` (`20 ns` period) with per-algorithm `ALG_MODE` builds:

| Metric | March mSR (`ALG_MODE=1`) | March mSR+ (`ALG_MODE=0`) | Report Source |
|---|---:|---:|---|
| Slice LUTs | `86` (`0.16%`) | `85` (`0.16%`) | [`impl_placed`](reports/standalone_ip/rtl_bist_top_utilization_placed.rpt) / [`power_msrplus`](reports/power/power_msrplus.txt) |
| Slice Registers (FFs) | `50` (`0.05%`) | `50` (`0.05%`) | Same |
| `CARRY4` / Bonded IOB | `9` / `120` (`60.00%`) | `9` / `120` (`60.00%`) | Same |
| Timing (`timing.xdc`) | **`WNS = -8.815 ns` (NOT met)** | — *(only mSR routed `.rpt` saved)* | [`timing_summary`](reports/standalone_ip/rtl_bist_top_timing_summary_routed.rpt) |
| Total Power (SAIF, Med. conf.) | `119 mW` (`0.119 W`) | `127 mW` (`0.127 W`) | [`power_msr.txt`](reports/power/power_msr.txt) / [`power_msrplus.txt`](reports/power/power_msrplus.txt) |
| Dynamic Power (Total / Core `Vccint` / I/O) | `14 mW` / `1 mW` (`0.001 A @ 1.0 V`) / `13 mW` | `22 mW` / `~1.11 mW` (`0.001109 A @ 1.0 V`) / `21 mW` | Same |
| Device Static Power | `105 mW` | `105 mW` | Same |
| Computed Energy / Test (`Total P x op_time`) | **`7.92 µJ`** (`119 mW x 66.56 µs`) | **`14.31 µJ`** (`127 mW x 112.64 µs`) | Calculated from saved SAIF power |

> **Important Standalone IP Timing & Power Caveats:**
> 1. **Timing failure on standalone I/O paths (`WNS = -8.815 ns`, `TNS = -129.086 ns`, 49 failing setup endpoints):** `constraints/timing.xdc` assigns `set_input_delay 10.000` and `set_output_delay 10.000` on a `20.000 ns` clock across unbuffered combinational I/O paths (`sram_read_data -> data_comp -> fail` and `op_idx -> sram_write_data`), leaving `0 ns` budget for logic+routing+IOB delay. Hold (`WHS = +0.246 ns`) and pulse width (`WPWS = 9.500 ns`) pass with zero violations.
> 2. **Power & SAIF match:** Both SAIF files (`38%` net match, `126/334` and `128/334`, Confidence: `Medium`) come from behavioral `march_tb` activity. Standalone total power and energy are dominated by Zynq device static power (`105 mW`) plus external switching across `120` I/O pins (`13–21 mW`), while core `Vccint` dynamic power is `~1 mW`.

<p align="center">
  <img src="docs/evidence/power_summary_standalone_ip.jpeg" alt="Standalone RTL-BIST IP SAIF Power Comparison" width="760"/>
</p>

---

## 6. Comparison with Reference IEEE Paper (Lin, Chiang & Wang, 2025)

Because the reference paper uses **TSMC 40 nm** (ASIC) and **Intel MAX 10** (FPGA), absolute power and area cannot be compared directly against Xilinx Zynq-7000; trends are shown side-by-side below:

| Parameter | Reference Paper (TSMC 40 nm / Intel MAX 10) | This Project (Vivado `XC7Z020` / `march_tb` + `golden.py`) |
|---|---|---|
| **Test Complexity** | `mSR = 13N` (6 phases), `mSR+ = 22N` (13 phases) | **Exact match:** `13N` (`3,328` ops) & `22N` (`5,632` ops) |
| **Table V Fault Classes** | `11 / 11` fault classes detected | **Exact match (`CASE 0..10`):** `11 / 11` fault classes detected |
| **Fault Coverage** | Paper 36-fault set (Table VIII): `mSR = 30/36 (83.33%)`, `mSR+ = 32/36 (88.89%)` | Our 35-primitive set (`fault_sram.v` / `golden.py`): `mSR = 31/35 (88.57%)`, `mSR+ = 35/35 (100%)` |
| **ASIC Silicon Area** | Paper Table IX (TSMC 40 nm): `mSR = 255.6 µm²`, `mSR+ = 248.8 µm²` *(Paper's `245.9 µm²` is `March AZ2`)* | Not synthesized to ASIC standard cells in this repository *(FPGA LUT/FF metrics reported above)* |
| **FPGA Power & Energy (@ 50 MHz)** | Intel MAX 10 (Table VI): `mSR = 127.37 mW` (`3.33 mW` core dyn, `3.25 µJ`); `mSR+ = 125.38 mW` (`1.36 mW` core dyn, `4.4 µJ`) | Standalone IP SAIF: `mSR = 119 mW` (`7.92 µJ`), `mSR+ = 127 mW` (`14.31 µJ`); ZedBoard `fpga_top` vectorless: `215 mW` (`106 mW` MMCM) |

---

## 7. How to Reproduce

### Python Golden Reference Model
```bash
python model/golden.py
```

### Icarus Verilog Full Simulation Regression (`CASE 0..10` & sweeps)
```bash
bash scripts/run_all.sh
```
Or run any individual case directly (`+ALG=0` for March mSR+, `+ALG=1` for March mSR):
```bash
mkdir -p out
iverilog -g2005 -o out/sim.vvp tb/march_tb.v tb/fault_sram.v rtl/*.v
vvp -n out/sim.vvp +CASE=4 +ALG=0
vvp -n out/sim.vvp +CASE=4 +ALG=1
```

### ModelSim / Questa
```tcl
vsim -do scripts/run_modelsim.do
```

### Vivado 2025.1 (ZedBoard `fpga_top` Default or Standalone IP)
1. **GUI:** Open [`the major project.xpr`](the%20major%20project.xpr) directly in Vivado 2025.1 (defaults to `fpga_top` + `constraints/zedboard.xdc`).
   - To switch between configurations inside the Vivado Tcl Console, run `source vivado/switch_config.tcl` (or `set cfg standalone; set alg_mode 0; source vivado/switch_config.tcl`).
2. **Clean Batch Reconstruction:**
   ```bash
   # Default: ZedBoard wrapper (fpga_top + zedboard.xdc)
   vivado -mode batch -source vivado/create_project.tcl

   # Standalone IP core with ALG_MODE=0 (mSR+) and timing.xdc
   vivado -mode batch -source vivado/create_project.tcl -tclargs standalone 0
   ```
   *(All simulation commands for Vivado XSim are also cataloged in [`docs/implementation_results/msr_vs_msrplus_run_commands.xlsx`](docs/implementation_results/msr_vs_msrplus_run_commands.xlsx).)*

---

## 8. Repository Structure

```text
.
├── README.md
├── .gitignore
├── the major project.xpr              # Self-contained Vivado 2025.1 project (default: fpga_top + zedboard.xdc)
├── rtl/                               # 9 synthesizable Verilog-2001 MBIST IP core modules
├── fpga/                              # ZedBoard wrapper (fpga_top.v: 100->50 MHz MMCM + 256x32 RAM + LEDs/SW)
├── constraints/                       # zedboard.xdc (board pins) & timing.xdc (standalone 50 MHz constraints)
├── tb/                                # Behavioral march_tb.v, fault_sram.v, and plot_vcd.py
├── model/                             # Python golden reference model (golden.py)
├── scripts/                           # run_all.sh, run_modelsim.do, and Vivado reports.tcl
├── vivado/                            # Portable create_project.tcl & switch_config.tcl
├── reports/
│   ├── fpga/                          # Verified Vivado 2025.1 fpga_top utilization, timing & power reports
│   ├── standalone_ip/                 # Saved Vivado 2025.1 rtl_bist_top utilization, timing & power reports
│   └── power/                         # SAIF-driven power_msr.txt & power_msrplus.txt
└── docs/
    ├── evidence/                      # Architecture SVG, Table V summary, power table, ZedBoard photo
    ├── implementation_results/        # msr_vs_msrplus_run_commands.xlsx workbook
    ├── screenshots/                   # Vivado XSim case waveforms, logs, SAF & CFdrd comparisons
    └── waveforms/                     # Rendered fig13_no_fault.png .. fig23_wdf.png waveform PNGs
```

---

## 9. Team, Supervision & Reference

- **Team Members (B.E. ECE, Vasavi College of Engineering, Hyderabad, 2026–2027):**
  - **S. Hrushikesh** (`1602-23-735-142`)
  - **Mohammad Fardin** (`1602-23-735-153`)
  - **Y. Sai Ruthwik** (`1602-23-735-171`)
- **Project Guide:** A. Srinivas, Assistant Professor, Department of ECE
- **Project Supervisors:** Dr. K. Veeraswamy, Professor & Dr. K. Deepti, Associate Professor, Department of ECE
- **Reference Paper:** M.-Y. Lin, W.-K. Chiang, and C.-H. Wang, *"Enhancing Memory BIST With an Optimized RTL-BIST IP Core: A Low-Power, High-Fault-Coverage Approach,"* *IEEE Trans. Very Large Scale Integr. (VLSI) Syst.*, vol. 33, no. 9, pp. 2556–2569, Sep. 2025.
