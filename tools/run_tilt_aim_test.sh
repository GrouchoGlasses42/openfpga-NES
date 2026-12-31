#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
source_root=${1:-$project_root}
out=${2:?Specify an output directory}
mkdir -p "$out"
# Start and restart of the sensor, with a model of the cartridge.
iverilog -g2012 -I"$project_root/tests" -s tilt_start_tb -o "$out/tilt_start" \
    "$source_root/target/pocket/tilt_supervisor.sv" "$source_root/target/pocket/edgba_bridge.sv" \
    "$project_root/tests/tilt_start_tb.sv" > "$out/start-compile.log" 2>&1
vvp -n "$out/tilt_start" > "$out/start.log" 2>&1 &
start_pid=$!
verilator --lint-only -Wno-fatal --top-module edgba_bridge \
    "$source_root/target/pocket/edgba_bridge.sv" > "$out/bridge-lint.log" 2>&1
verilator --binary --timing -O2 -Wno-fatal --top-module tilt_aim_tb --Mdir "$out/obj" \
    "$source_root/target/pocket/tilt_aim.sv" "$source_root/rtl/upstream/zapper.sv" \
    "$project_root/tests/tilt_aim_tb.sv" \
    > "$out/compile.log" 2>&1
"$out/obj/Vtilt_aim_tb" > "$out/run.log" 2>&1
cat "$out/run.log"
grep -q '^PASS tilt_aim' "$out/run.log"
wait "$start_pid"
grep -E '^(ok|FAIL|PASS|bridge|supervisor|power)' "$out/start.log"
grep -q '^PASS tilt start' "$out/start.log"
