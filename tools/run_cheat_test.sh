#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
source_root=${1:-$project_root}
out=${2:?Specify an output directory}
mkdir -p "$out"
# Verilator needs the two procedurally assigned outputs declared as variables.
sed -E 's/^([[:space:]]*)output (genie_ovr|\[DATA_WIDTH - 1:0\] genie_data)/\1output logic \2/' \
    "$source_root/rtl/upstream/cheatcodes.sv" > "$out/cheatcodes.sv"
verilator --binary --timing -O2 -Wno-fatal --top-module cheat_codes_tb --Mdir "$out/obj" \
    "$source_root/target/pocket/cheat_codes.sv" "$out/cheatcodes.sv" \
    "$project_root/tests/cheat_codes_tb.sv" > "$out/compile.log" 2>&1
"$out/obj/Vcheat_codes_tb" > "$out/run.log" 2>&1 || { cat "$out/run.log"; exit 1; }
cat "$out/run.log"
grep -q '^PASS cheat codes' "$out/run.log"
