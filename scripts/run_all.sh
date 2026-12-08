#!/usr/bin/env bash
# Icarus Verilog flow: compile (strict Verilog-2001), run Table V cases, sweeps, golden check, robustness suite.
set -e
cd "$(dirname "$0")/.."
mkdir -p out/figs
iverilog -g2001 -Wall -o out/sim.vvp tb/march_tb.v tb/fault_sram.v rtl/*.v

names=(no_fault saf tf cfid cfdrd cfin rdf_drdf irf cftr cfwd wdf)
for c in $(seq 0 10); do
  vvp -n out/sim.vvp +CASE=$c +VCD=out/case$c.vcd > out/case$c.log
  if grep -q "ASSERTION ERROR" out/case$c.log; then cat out/case$c.log; exit 1; fi
  grep -q "^RESULT " out/case$c.log || { cat out/case$c.log; exit 1; }
  grep RESULT out/case$c.log
done

echo "--- March mSR (baseline) on the same cases"
for c in $(seq 0 10); do
  vvp -n out/sim.vvp +CASE=$c +ALG=1 > out/msr_case$c.log
  if grep -q "ASSERTION ERROR" out/msr_case$c.log; then cat out/msr_case$c.log; exit 1; fi
  grep -q "^RESULT " out/msr_case$c.log || { cat out/msr_case$c.log; exit 1; }
  grep RESULT out/msr_case$c.log
done

echo "--- single-primitive sweeps"
for c in 4 8 9; do
  n=8; [ $c = 9 ] && n=4; det=0
  for p in $(seq 0 $((n-1))); do
    vvp -n out/sim.vvp +CASE=$c +PRIM=$p > out/prim_tmp.log
    if grep -q "ASSERTION ERROR" out/prim_tmp.log; then cat out/prim_tmp.log; exit 1; fi
    grep -q "status=FAIL" out/prim_tmp.log && det=$((det+1))
  done
  echo "case $c (${names[$c]}): $det/$n primitives detected"
done

echo "--- golden model"
python3 model/golden.py

echo "--- robustness & edge-case self-checking suite"
iverilog -g2001 -Wall -o out/robustness.vvp tb/march_robustness_tb.v tb/fault_sram.v rtl/*.v
vvp -n out/robustness.vvp | tee out/robustness.log
grep -qE "ROBUSTNESS_SUMMARY passed=[0-9]+ failed=0$" out/robustness.log || exit 1
if grep -q "ASSERTION" out/robustness.log; then exit 1; fi

if python3 -c "import matplotlib" 2>/dev/null; then
  for c in $(seq 0 10); do
    python3 tb/plot_vcd.py out/case$c.vcd out/figs/fig$((13+c))_${names[$c]}.png \
      "Fig. $((13+c)) equivalent: ${names[$c]}"
  done
  echo "figures in out/figs/"
fi
