# RTL-BIST IP core with March mSR+ (reimplementation, phase 1)

Reference: M.-Y. Lin, W.-K. Chiang, C.-H. Wang, "Enhancing Memory BIST With an
Optimized RTL-BIST IP Core: A Low-Power, High-Fault-Coverage Approach,"
IEEE TVLSI, vol. 33, no. 9, pp. 2556-2569, Sep. 2025.

Phase 1 covers the results that can be matched exactly: the algorithm, the IP
core structure, the complexity, and the functional fault-detection results.
Power (Table VI), area (Table IX) and total fault coverage out of 36
(Table VIII, Fig. 24) are left for phase 2.

## Results vs paper

| Paper item | Paper says | This implementation | Match |
|---|---|---|---|
| Table II / Fig. 1 | 13 steps S0-S12 | FSM `bist_ctrl`, element ROM S0-S12 | Exact |
| Table VII (mSR+ row) | 22N | `op_count` = 5632 = 22 x 256 | Exact |
| Fig. 3 | 8 blocks | same 8 modules, same instance names | Same structure |
| Fig. 13 | no fault, pass | PASS, error_count 0, fail_addr 0xFF | Exact |
| Fig. 14 / Table V SAF | 0x10 SA0, 0x11 SA1 detected | detected (0x10 in S2, 0x11 in S3) | Exact |
| Fig. 15 / TF | 0x08, 0x07 detected | detected (0x08 in S2, 0x07 in S3) | Exact |
| Fig. 16 / CFid | victims 0x07, 0x08, 0x11, 0x12 | all 4 detected | Exact |
| Fig. 17 / CFdrd | all detected, 0x10-0x24 | all 8 victims detected | Exact |
| Sec. IV-D | CFdrd 8/8 | 8/8 primitives (single-fault sweep) | Exact |
| Fig. 18 / CFin | 0x05, 0x08, 0x09, 0x12 | both victims detected | Exact |
| Fig. 19 / RDF, DRDF | 0x08, 0x09 detected | detected (DRDF 0x09 caught by the S3/S4 read-after-read) | Exact |
| Fig. 20 / IRF | 0x0A, 0x0B detected | detected | Exact |
| Fig. 21 / CFtr | 8 addresses detected | all 4 victims detected | Exact |
| Sec. IV-D | CFtr 8/8 | 8/8 primitives | Exact |
| Fig. 22 / CFwd | detected | detected (4/4 primitives) | Exact |
| Fig. 23 / WDF | 0x0A, 0x0B, 0x0C detected | victims 0x0A, 0x0C detected | Exact |

Waveform figures (`out/figs/`) use the paper's testbench signal names
(`/march_tb/clk, start_test, data_read, fail, fail_addr, addr_test, wren,
data_write, finish_test`). The sequence and behaviour match the paper. The
time axis does not: the paper does not give memory size or clock for these
figures, and Fig. 12 is a SignalTap capture taken on the FPGA, not a simulation.

The RTL is cross-checked against a Python golden model (`model/golden.py`):
all 146 failing reads across the 11 cases are identical (step, address,
expected, read value).

## March mSR vs March mSR+ (Table IV)

The same core also runs the baseline March mSR (`jtag_instruction = 4'h2`,
testbench `+ALG=1`). Same 10 fault cases, each fault also injected alone:

| Metric (Table IV) | March mSR | March mSR+ |
|---|---|---|
| Number of operations | 13N = 3328 (`op_count`) | 22N = 5632 |
| Test sequence | 6 phases (`state` 0-5) | 13 phases (`state` 0-12) |
| Run time @ 50 MHz | 3329 cycles = 66.6 us | 5633 cycles = 112.7 us |
| SAF, TF, CFin, RDF, DRDF, IRF, CFtr | all detected | all detected |
| CFid (4 victims) | 3/4 - misses 0x11 (aggressor 0x10) | 4/4 |
| CFdrd (8) | 6/8 - misses 18->19 and 13->12 | 8/8 |
| CFwd (4) | 3/4 - misses 1F->21 | 4/4 |
| WDF victims 0x0A, 0x0C | 0x0A only | both |
| Faults detected (single-fault runs) | 31/35 | 35/35 |

Table IV lists mSR "supported faults" as only SAF, TF, CFid; the paper's own
Table VIII also credits mSR with RDF, IRF, DRDF and CFdrd, so that list is
incomplete. Power (Table IV "power efficiency") is phase 2.

Separate builds per algorithm (for separate power / utilization reports):
`rtl_bist_top` parameter `ALG_MODE` = 0 (mSR+ only), 1 (mSR only),
2 (both, run-time select; default). In Vivado:
`set_property generic {ALG_MODE=0} [current_fileset]` before synthesis.

## Design

- Memory: 256 x 32 (8-bit address from Fig. 3), solid 00000000/FFFFFFFF
  backgrounds as in the paper's ModelSim figures.
- One memory operation per clock. 50 MHz clock (paper's power setup).
- Run time: 5632 operations, 5633 cycles from start to `finish_test` (1 start cycle + 22N).
- `jtag_instruction = 4'h1` starts March mSR+, `4'h2` starts March mSR, `4'h0` is normal mode.

| Module | Paper block | Role |
|---|---|---|
| `test_mode_ctrl` | Test_Mode_Control | decodes `jtag_instruction`, start pulse |
| `bist_ctrl` | BIST_Controller | March mSR+ FSM (Table II) |
| `addr_gen` | Address_Generator | up/down address counter |
| `pattern_gen` | Pattern_Generator | write / expected data |
| `data_comp` | Data_Comparator | read compare -> `fail` |
| `fault_log` | Fault_Logger | error count, first fail address |
| `status_mon` | Status_Monitor | status, operation counter |
| `pass_fail` | Pass_Fail_Indicator | pass/fail LEDs |
| `rtl_bist_top` | top | wiring as Fig. 3 |

Ports added to the Fig. 3 top: `sram_wren`, `sram_rden` (Fig. 3 has no SRAM
write enable, which a real SRAM needs), `fail`, `fail_addr`, `bist_state`,
`op_count`.

## Fault models used

Table I defines each fault in one line, so the exact behaviour is chosen here.
Addresses are the paper's (Table V). A cell is one 32-bit word.

| Case | Model |
|---|---|
| SAF | 0x10 stuck at 0, 0x11 stuck at 1 |
| TF | 0x08 cannot go 0->1, 0x07 cannot go 1->0 |
| CFid | rising write on 0x06/0x09 forces 0x07/0x08 to 0; falling write on 0x10/0x13 forces 0x11/0x12 to 1 |
| CFdrd | reading aggressor value x flips the victim if it holds y; 8 pairs (all x, y, both address orders) inside 0x10-0x24 |
| CFin | rising write on 0x05 inverts 0x08; falling write on 0x12 inverts 0x09 |
| RDF | 0x08: a read flips the cell and returns the flipped value |
| DRDF | 0x09: a read returns the correct value but flips the cell |
| IRF | 0x0A, 0x0B: a read returns the inverted value, cell unchanged |
| CFtr | victim transition fails while aggressor holds x; pairs 0x05->0x08, 0x1F->0x21, 0x12->0x09, 0x26->0x23, up and down (8 primitives) |
| CFwd | writing x to the aggressor also writes x to the victim; same pairs as CFtr |
| WDF | a transition write on word line 0x0B inverts neighbours 0x0A and 0x0C |

## Paper inconsistencies found

- Algorithm 1 (pseudo-code) and Table VII (S11 written as down(r0)) differ from
  Tables II/III. Tables II/III are used here; Table VII's down(r0) would fail
  on a fault-free memory because every cell holds 1 after S9.
- Table I swaps the names CFid/CFin; the standard meaning (CFid = idempotent,
  CFin = inversion) is used, which also matches Table V's CFid description.
- Table II S11 is ⇓(r1) but its description says "verify all bits are 0".
- Table V figure references are one higher than the actual figure captions.

## How to run

Icarus Verilog (free):

    ./run_all.sh

ModelSim / Questa (set CASE inside the file, 0..10):

    vsim -do run_modelsim.do

Vivado: add `rtl/*.v` and `sim/*.v`, set `march_tb` as top, add
`+CASE=1` under simulation "more options" (xsim: `-testplusarg CASE=1`).

`+ALG=1` runs March mSR instead of mSR+ (Vivado: `-testplusarg ALG=1`).

Cases: 0 none, 1 SAF, 2 TF, 3 CFid, 4 CFdrd, 5 CFin, 6 RDF+DRDF, 7 IRF,
8 CFtr, 9 CFwd, 10 WDF. `+PRIM=k` keeps only fault k of a case.

## Files

    rtl/   8 IP core modules + rtl_bist_top.v   (synthesizable)
    sim/   fault_sram.v, march_tb.v, plot_vcd.py (simulation only)
    model/ golden.py                             (reference model)
    out/   logs, VCD dumps, figs/ (waveform PNGs)
