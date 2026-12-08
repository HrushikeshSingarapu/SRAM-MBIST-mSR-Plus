# SRAM MBIST IP Core — Optimized March mSR+ vs. March mSR

**Project Title:** Enhancing Memory BIST with an Optimized RTL-BIST IP Core using the March mSR+ Algorithm  
**Target Memory:** Configurable Single-Port SRAM (`AW=8`, `DW=32`, `256 x 32` words; scalable `op_count` for larger `AW`)  
**Target FPGA:** Xilinx Zynq-7000 SoC (`xc7z020clg484-1` — Digilent ZedBoard)  
**Tools:** Vivado 2025.1, Icarus Verilog (`iverilog`/`vvp`), ModelSim/Questa, Python 3

---

## 1. Overview & Motivation

Modern System-on-Chip (SoC) architectures dedicate a large fraction of silicon area to embedded SRAM, making memory arrays a primary source of manufacturing defects. External ATE testing cannot easily access deeply buried on-chip arrays at speed, so Memory Built-In Self-Test (MBIST) is used to generate test sequences and check responses directly on chip.

This project presents a modular Verilog-2001 RTL re-implementation and independent verification of the **RTL-BIST IP core** proposed by Lin, Chiang, and Wang (IEEE TVLSI, Sept. 2025), supporting both the baseline **March mSR** (`13N`, 6 steps) and enhanced **March mSR+** (`22N`, 13 steps) algorithms. Every functional, edge-case, and hardware timing behavior has been verified across:

1. An independent **Python golden reference model** ([`model/golden.py`](model/golden.py)).
2. Self-checking **Verilog functional & robustness simulations** ([`tb/march_tb.v`](tb/march_tb.v) and [`tb/march_robustness_tb.v`](tb/march_robustness_tb.v)) using a behavioral **fault-injection SRAM** ([`tb/fault_sram.v`](tb/fault_sram.v)).
3. **Vivado 2025.1** synthesis, placement, routing, static timing analysis, and SAIF-driven power analysis on `xc7z020clg484-1`.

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

**Why March mSR+ improves detection:** Back-to-back read sequences (`S3`/`S4` ascending and `S10`/`S11` descending), bidirectional read-then-write steps (`S5`, `S8`, `S9`), and single write transitions expose destructive-read coupling faults (`CFdrd`) and write-disturb faults (`WDF`) masked in `March mSR`.

---

## 3. MBIST Architecture, RTL Modules & Robustness Improvements

<p align="center">
  <img src="docs/evidence/rtl_bist_architecture.svg" alt="RTL-BIST IP Core Block Diagram" width="880"/>
</p>

| Module | File | Role |
|---|---|---|
| Top IP Core | [`rtl/rtl_bist_top.v`](rtl/rtl_bist_top.v) | Connects all 8 blocks; parameters `AW=8`, `DW=32`, `ALG_MODE`, `OW=(AW<=11)?16:(AW+5)` |
| Test Mode Control | [`rtl/test_mode_ctrl.v`](rtl/test_mode_ctrl.v) | Decodes `jtag_instruction[3:0]` (`4'h0` normal, `4'h1` mSR+, `4'h2` mSR); busy-gated start pulse |
| BIST Controller | [`rtl/bist_ctrl.v`](rtl/bist_ctrl.v) | Shared FSM + combinational step ROM (`S0..S5` / `S0..S12`); defensive `!busy` start guard |
| Address Generator | [`rtl/addr_gen.v`](rtl/addr_gen.v) | Up/down address counter (`0x00` to `0xFF`) with `addr_last` terminal flag |
| Pattern Generator | [`rtl/pattern_gen.v`](rtl/pattern_gen.v) | Replicates `op_val` across `DW` bits (`0x00000000` / `0xFFFFFFFF`) for write & expected read |
| Data Comparator | [`rtl/data_comp.v`](rtl/data_comp.v) | Combinational comparator asserting `fail` (`compare_error`) on same-cycle active `sram_rden` |
| Fault Logger | [`rtl/fault_log.v`](rtl/fault_log.v) | Saturating 8-bit `error_count` (`0..255`), latches first `fail_addr` (`0xFF` = none) & `fail_type` |
| Status Monitor | [`rtl/status_mon.v`](rtl/status_mon.v) | Registers `last_addr` and counts memory accesses in `op_count` (scalable/saturating `[OW-1:0]`) |
| Pass/Fail Indicator | [`rtl/pass_fail.v`](rtl/pass_fail.v) | Drives `pass_led` and `fail_led` once `test_done` asserts |

### Supported Configurations (`ALG_MODE` vs. `+ALG`)

- **Build-time parameter `ALG_MODE`** (on [`rtl/rtl_bist_top.v`](rtl/rtl_bist_top.v)):
  - `ALG_MODE = 2` *(default)*: Synthesizes both algorithms; selected via `jtag_instruction` (`4'h1` = mSR+, `4'h2` = mSR).
  - `ALG_MODE = 0`: Retains only **March mSR+** logic in synthesis.
  - `ALG_MODE = 1`: Retains only **March mSR** logic in synthesis.
- **Simulation plusarg `+ALG`** (on [`tb/march_tb.v`](tb/march_tb.v)): `+ALG=0` drives `4'h1` (**March mSR+**), `+ALG=1` drives `4'h2` (**March mSR**).

### RTL Robustness Review & Fixes Applied

A systematic review of edge cases identified and resolved the following issues without altering March test sequences or default `256 x 32` ports:
1. **Busy-state restart & instruction transition hazard ([`rtl/test_mode_ctrl.v`](rtl/test_mode_ctrl.v), [`rtl/bist_ctrl.v`](rtl/bist_ctrl.v)):** Previously `test_start` ignored `busy`, allowing an overlapping `0 -> BIST` pulse to abort an active test, clear `error_count`/`op_count`, and overwrite `alg_sel` mid-flight. Also, direct `4'h1 -> 4'h2` switches when idle missed `~run_q`. Fixed by gating `test_start = ~busy & run & (~run_q | (jtag_instruction != instr_q))` and latching `alg_sel` / `bist_ctrl` start only when `!busy`.
2. **Large-array `op_count` overflow ([`rtl/status_mon.v`](rtl/status_mon.v), [`rtl/rtl_bist_top.v`](rtl/rtl_bist_top.v)):** Fixed 16-bit `op_count` overflowed above `AW=11` (`22 * 4096 = 90,112 > 65,535`). Parameterized `OW = (AW <= 11) ? 16 : (AW + 5)` (keeping `[15:0]` identical for default `AW=8`), cleared `last_addr` on `clear`, and added saturation protection.
3. **SRAM read-latency assumption (by design):** `rtl_bist_top` expects a **zero-cycle asynchronous-read SRAM** (`sram_read_data` valid within the same cycle as `sram_rden`/`sram_addr`, matching `fpga_top` distributed LUT-RAM and `tb/fault_sram.v`). Documented directly in RTL and constraints; connecting a 1-cycle registered synchronous BRAM requires an explicit pipeline stage.

---

## 4. Fault Models & Verification Methodology

> **Scope Note:** Simulation injects fault behaviors into a **behavioral Verilog SRAM model** ([`tb/fault_sram.v`](tb/fault_sram.v), `256 x 32`, `NF = 8`). Coverage results validate detection over the modeled `CASE 0..10` and `35`-primitive fault sets, not physical defects or an exhaustive fault universe.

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

- **Single-Primitive Detection (`+PRIM=k` & `golden.py`, `35` isolated primitives):** `mSR+` detects **`35 / 35`** (`CFdrd 8/8`, `CFtr 8/8`, `CFwd 4/4`); `mSR` detects **`31 / 35`** (`CFdrd 6/8`, `CFtr 8/8`, `CFwd 3/4`).
- **Self-Checking Assertions ([`tb/march_tb.v`](tb/march_tb.v) & [`tb/march_robustness_tb.v`](tb/march_robustness_tb.v)):** Strictly IEEE 1364-2001 Verilog compatible (`iverilog -g2001`, `xvlog`, and ModelSim-portable using `$display("ASSERTION ERROR: ...")` + `$finish`, with non-zero exit enforcement in [`scripts/run_all.sh`](scripts/run_all.sh)). Every regression run verifies zero unexpected `X/Z` values on primary outputs, exact `op_count` (`5632`/`3328`), `test_done` & `pass_led`/`fail_led` invariants, `fail_addr`, `fail_type` (`2'b10` and `2'b11`), mid-test async reset recovery, busy-state start suppression, held/repeated instruction suppression, close completion-boundary restarts, invalid codes (`4'h3..4'hF`), and `AW=12` (`90,112` ops) counter non-overflow (`30/30` robustness assertions passing).

<p align="center">
  <img src="docs/evidence/tableV_ours.png" alt="Summary of March mSR+ Simulation Verification Results" width="760"/>
</p>

### Visual Evidence & Workbook Included in `docs/`

- **Rendered waveform plots:** [`docs/waveforms/fig13_no_fault.png`](docs/waveforms/fig13_no_fault.png) – [`docs/waveforms/fig23_wdf.png`](docs/waveforms/fig23_wdf.png)
- **Vivado XSim screenshots & logs (`44` files):** [`docs/screenshots/`](docs/screenshots) (all 11 cases + `mSR` vs `mSR+` `SAF`/`CFdrd` victim captures)
- **Vivado Simulation Command Workbook:** [`docs/implementation_results/msr_vs_msrplus_run_commands.xlsx`](docs/implementation_results/msr_vs_msrplus_run_commands.xlsx)

---

## 5. Standalone Timing Investigation & Vivado 2025.1 Results (`XC7Z020CLG484-1`)

Two separate Vivado configurations are maintained **strictly apart**:

### Standalone Timing Failure Investigation (Historical Baseline vs. Revised Constraints)

The original standalone `rtl_bist_top` (`ALG_MODE=1`) build ([preserved historical report](reports/standalone_ip/rtl_bist_top_timing_summary_routed.rpt)) failed `50 MHz` (`20.000 ns`) timing with **`WNS = -8.815 ns`**, **`TNS = -129.086 ns`**, and **49 failing setup endpoints**:
1. **Worst Path #1 (`sram_read_data[29] -> data_comp -> fail`, `WNS = -8.815 ns`):** A purely combinational input-to-output path (`IBUF 0.947 ns + LUT/CARRY4/LUT 1.007 ns + OBUF 2.681 ns + route 4.144 ns = 8.780 ns`). The original XDC applied a blanket `10.000 ns` input delay **plus** `10.000 ns` output delay (`20.000 ns` total on a `20.000 ns` period), leaving **`-0.035 ns`** internal timing budget for any combinational I/O path.
2. **Worst Path #2 (`bist_ctrl/op_idx_reg[1]/C -> sram_write_data[1]`, `WNS = -3.613 ns`, representing 48 failing registered output paths):** Because `clk` enters through an un-deskewed `IBUF + BUFG` (`5.146 ns` source clock insertion delay) and `sram_write_data` drives 32 unconstrained pins (`8.432 ns` logic + OBUF + route), total clock-to-pin delay reaches `13.577 ns`, exceeding the old `9.965 ns` budget (`20.000 - 10.000 - 0.035 ns`).

**Constraint Revision ([`constraints/timing.xdc`](constraints/timing.xdc)):** Because no external discrete SRAM part datasheet exists in project specs (the IP is intended for on-chip integration alongside zero-cycle SRAM), `constraints/timing.xdc` now documents explicit **provisional** per-interface constraints (no false paths or dropped checks): `clk = 20.000 ns` (`0.100 ns` jitter), `sram_read_data` `-max 6.000 / -min 2.000` (fast/integrated SRAM return), `jtag_instruction` & `reset` `-max 4.000 / -min 2.000`, and SRAM/status outputs `-max 4.000 / -min 0.000`.

### Summary of Vivado 2025.1 Implementation Results (Separated by Configuration)

| Configuration / Top | XDC & Report Folder | LUTs | FFs | BRAM / DSP | WNS (ns) | TNS / Failing Setup | WHS (ns) | Critical Setup Path | Power (Confidence) |
|---|---|---:|---:|---:|---:|---|---:|---|---|
| **ZedBoard Wrapper** (`fpga_top`, updated default) | `zedboard.xdc` ([`reports/fpga_updated/`](reports/fpga_updated)) | **68** (`0.13%`) *(4 LUT-RAM)* | **37** (`0.03%`) | `0` / `0` | **`+13.004`** | `0.000` (**0** / 123) | `+0.108` | `u_bist/bist_ctrl/op_idx_reg[0]/C -> u_bist/fault_log/error_count_reg[0]/CE` | `0.215 W` (`0.106 W` MMCM, `0.107 W` static, vectorless Low) |
| **Standalone IP — Historical** (`rtl_bist_top`, `ALG_MODE=1`) | Old `timing.xdc` ([`reports/standalone_ip/`](reports/standalone_ip)) | `86` (`0.16%`) | `50` (`0.05%`) | `0` / `0` | **`-8.815`** | `-129.086` (**49** / 179) | `+0.246` | `sram_read_data[29] -> fail` | `0.119 W` SAIF (`mSR` `7.92 µJ`), `0.127 W` SAIF (`mSR+` `14.31 µJ`, Med.) |
| **Standalone IP — Updated `mSR+`** (`rtl_bist_top`, `ALG_MODE=0`) | Revised `timing.xdc` ([`reports/standalone_ip_updated/`](reports/standalone_ip_updated)) | `84` (`0.16%`) | `54` (`0.05%`) | `0` / `0` | **`+0.057`** | `0.000` (**0** / 234) | `+0.073` | `sram_read_data[4] -> fail` | `0.121 W` (`0.017 W` dyn [`0.016 W` I/O], `0.105 W` static, vectorless Low) |
| **Standalone IP — Updated `mSR`** (`rtl_bist_top`, `ALG_MODE=1`) | Revised `timing.xdc` ([`reports/standalone_ip_updated/`](reports/standalone_ip_updated)) | `83` (`0.16%`) | `54` (`0.05%`) | `0` / `0` | **`+0.075`** | `0.000` (**0** / 235) | `+0.140` | `sram_read_data[2] -> fail` | `0.115 W` (`0.011 W` dyn [`0.010 W` I/O], `0.105 W` static, vectorless Low) |
| **Standalone IP — Updated Dual** (`rtl_bist_top`, `ALG_MODE=2`) | Revised `timing.xdc` ([`reports/standalone_ip_updated/`](reports/standalone_ip_updated)) | `90` (`0.17%`) | `55` (`0.05%`) | `0` / `0` | **`+0.071`** | `0.000` (**0** / 236) | `+0.175` | `bist_ctrl/state_reg[3]/C -> sram_write_data[2]` | `0.120 W` (`0.015 W` dyn [`0.014 W` I/O], `0.105 W` static, vectorless Low) |

> **Honest Timing & Hardware Limitations:**
> - **Standalone I/O margin is razor-thin (`+0.057 ns` / `+0.075 ns`):** Even under provisional constraints, off-chip `IBUF`/`OBUF`/`BUFG` pad delays consume `~13–14 ns` of the `20 ns` period. If connected off-chip to a slow external async SRAM (`tAA >= 10 ns`) with combinational `fail` sampled externally, `50 MHz` timing cannot be closed without output pipelining or on-chip integration (inside `fpga_top`, internal Slack is **`+13.004 ns`**).
> - **SAIF power reports ([`reports/power/`](reports/power)):** Historical SAIF runs (`38%` net match, `Medium` confidence) yield `119 mW` (`14 mW` dyn: `13 mW` I/O + `~1 mW` core; `105 mW` static -> `7.92 µJ`) for `mSR` and `127 mW` (`22 mW` dyn: `21 mW` I/O + `~1.11 mW` core; `105 mW` static -> `14.31 µJ`) for `mSR+`, dominated by Zynq static power + 120-pin I/O switching.
> - **ZedBoard physical hardware evidence ([`docs/evidence/zedboard_platform.jpg`](docs/evidence/zedboard_platform.jpg)):** Shows the target Digilent ZedBoard platform; bitstream files and powered LED photos are not stored in this repository.

<p align="center">
  <img src="docs/evidence/power_summary_standalone_ip.jpeg" alt="Standalone RTL-BIST IP SAIF Power Comparison" width="760"/>
</p>

---

## 6. Comparison with Reference IEEE Paper (Lin, Chiang & Wang, 2025)

| Parameter | Reference Paper (TSMC 40 nm / Intel MAX 10) | This Project (`XC7Z020` / `march_tb` + `golden.py`) |
|---|---|---|
| **Test Complexity** | `mSR = 13N` (6 phases), `mSR+ = 22N` (13 phases) | **Exact match:** `13N` (`3,328` ops) & `22N` (`5,632` ops) |
| **Table V Fault Classes** | `11 / 11` fault classes detected | **Exact match (`CASE 0..10`):** `11 / 11` classes detected |
| **Fault Coverage** | Paper 36-fault set (Table VIII): `mSR = 30/36 (83.33%)`, `mSR+ = 32/36 (88.89%)` | Our 35-primitive set: `mSR = 31/35 (88.57%)`, `mSR+ = 35/35 (100%)` |
| **ASIC Area** | Paper Table IX (TSMC 40 nm): `mSR = 255.6 µm²`, `mSR+ = 248.8 µm²` *(Paper's `245.9 µm²` is `March AZ2`)* | Not synthesized to ASIC cells in this repository *(FPGA LUT/FF metrics reported above)* |
| **FPGA Power (@ 50 MHz)** | Intel MAX 10 (Table VI): `mSR = 127.37 mW` (`3.25 µJ`), `mSR+ = 125.38 mW` (`4.4 µJ`) | Standalone SAIF: `119 mW` (`7.92 µJ`) / `127 mW` (`14.31 µJ`); `fpga_top` vectorless: `215 mW` (`106 mW` MMCM) |

---

## 7. How to Reproduce

### Python Golden Reference Model
```bash
python model/golden.py
```

### Icarus Verilog Full Regression (`CASE 0..10`, Primitive Sweeps & Robustness Assertions)
```bash
bash scripts/run_all.sh
```
Or run individually:
```bash
mkdir -p out
iverilog -g2001 -Wall -o out/robustness.vvp tb/march_robustness_tb.v tb/fault_sram.v rtl/*.v
vvp -n out/robustness.vvp

iverilog -g2001 -Wall -o out/sim.vvp tb/march_tb.v tb/fault_sram.v rtl/*.v
vvp -n out/sim.vvp +CASE=4 +ALG=0   # March mSR+ on CFdrd
vvp -n out/sim.vvp +CASE=4 +ALG=1   # March mSR  on CFdrd
```

### Vivado 2025.1
- **GUI:** Open [`the major project.xpr`](the%20major%20project.xpr) (defaults to `fpga_top` + `constraints/zedboard.xdc`). Run `set cfg standalone; set alg_mode 2; source vivado/switch_config.tcl` in the Tcl Console to switch to standalone `rtl_bist_top`.
- **Clean Batch Reconstruction:**
  ```bash
  vivado -mode batch -source vivado/create_project.tcl                    # ZedBoard fpga_top (default)
  vivado -mode batch -source vivado/create_project.tcl -tclargs standalone 2  # Standalone dual-alg
  vivado -mode batch -source vivado/create_project.tcl -tclargs standalone 1  # Standalone mSR only
  ```

---

## 8. Repository Structure

```text
.
├── README.md
├── .gitignore
├── the major project.xpr              # Self-contained Vivado 2025.1 project (default: fpga_top + zedboard.xdc)
├── rtl/                               # 9 synthesizable Verilog-2001 MBIST IP modules
├── fpga/                              # fpga_top.v (ZedBoard wrapper: MMCM + 256x32 RAM + LEDs/SW)
├── constraints/                       # zedboard.xdc & revised provisional timing.xdc
├── tb/                                # march_tb.v, march_robustness_tb.v, fault_sram.v, plot_vcd.py
├── model/                             # golden.py reference model
├── scripts/                           # run_all.sh, run_modelsim.do, reports.tcl
├── vivado/                            # create_project.tcl & switch_config.tcl
├── reports/
│   ├── fpga/                          # Initial verified fpga_top reports
│   ├── fpga_updated/                  # Verified fpga_top reports after RTL robustness updates
│   ├── standalone_ip/                 # Historical standalone rtl_bist_top reports (incl. WNS = -8.815 ns)
│   ├── standalone_ip_updated/         # Verified standalone reports under revised timing.xdc (ALG_MODE=0, 1, 2)
│   └── power/                         # Historical SAIF-driven power_msr.txt & power_msrplus.txt
└── docs/
    ├── evidence/                      # Architecture SVG, Table V, power table, ZedBoard photo
    ├── implementation_results/        # msr_vs_msrplus_run_commands.xlsx
    ├── screenshots/                   # 44 Vivado XSim case waveforms, logs, SAF & CFdrd comparisons
    └── waveforms/                     # Rendered fig13_no_fault.png .. fig23_wdf.png PNGs
```

---

## 9. Team, Supervision & Reference

- **Team Members (B.E. ECE, Vasavi College of Engineering, Hyderabad, 2026–2027):** S. Hrushikesh (`1602-23-735-142`), Mohammad Fardin (`1602-23-735-153`), Y. Sai Ruthwik (`1602-23-735-171`)
- **Project Guide:** A. Srinivas, Assistant Professor, Department of ECE
- **Project Supervisors:** Dr. K. Veeraswamy, Professor & Dr. K. Deepti, Associate Professor, Department of ECE
- **Reference Paper:** M.-Y. Lin, W.-K. Chiang, and C.-H. Wang, *"Enhancing Memory BIST With an Optimized RTL-BIST IP Core: A Low-Power, High-Fault-Coverage Approach,"* *IEEE Trans. Very Large Scale Integr. (VLSI) Syst.*, vol. 33, no. 9, pp. 2556–2569, Sep. 2025.
