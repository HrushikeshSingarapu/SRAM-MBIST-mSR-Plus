#!/usr/bin/env bash
# Icarus Verilog flow: compile, run all 11 Table V cases, sweeps, golden check, figures.
set -e
cd "$(dirname "$0")/.."
mkdir -p out/figs
iverilog -g2005 -o out/sim.vvp tb/march_tb.v tb/fault_sram.v rtl/*.v

names=(no_fault saf tf cfid cfdrd cfin rdf_drdf irf cftr cfwd wdf)
for c in $(seq 0 10); do
  vvp -n out/sim.vvp +CASE=$c +VCD=out/case$c.vcd > out/case$c.log
  grep RESULT out/case$c.log
done

echo "--- March mSR (baseline) on the same cases"
for c in $(seq 0 10); do vvp -n out/sim.vvp +CASE=$c +ALG=1 | grep RESULT; done

echo "--- single-primitive sweeps"
for c in 4 8 9; do
  n=8; [ $c = 9 ] && n=4; det=0
  for p in $(seq 0 $((n-1))); do
    vvp -n out/sim.vvp +CASE=$c +PRIM=$p | grep -q "status=FAIL" && det=$((det+1))
  done
  echo "case $c (${names[$c]}): $det/$n primitives detected"
done

echo "--- golden model"
python3 model/golden.py

echo "--- robustness & edge-case self-checking suite"
iverilog -g2005 -o out/robustness.vvp tb/march_robustness_tb.v tb/fault_sram.v rtl/*.v
vvp -n out/robustness.vvp

if python3 -c "import matplotlib" 2>/dev/null; then
  for c in $(seq 0 10); do
    python3 tb/plot_vcd.py out/case$c.vcd out/figs/fig$((13+c))_${names[$c]}.png \
      "Fig. $((13+c)) equivalent: ${names[$c]}"
  done
  echo "figures in out/figs/"
fi
