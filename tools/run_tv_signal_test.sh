#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
source_root=${1:-$project_root}
out=${2:?Specify an output directory}
mkdir -p "$out"
python3 "$project_root/tools/prepare_video_regression.py" --source "$source_root" --out "$out"
verilator --binary --timing -j 2 -O2 -Wno-fatal --top-module tv_signal_tb \
    --Mdir "$out/obj" "$source_root/rtl/upstream/regs_savestates.sv" \
    "$project_root/tests/ereg_model.sv" "$out/ppu.sv" \
    "$source_root/rtl/upstream/composite_board.sv" "$out/pocket_video_ports.sv" \
    "$source_root/target/pocket/composite_blend.sv" "$source_root/target/pocket/tv_signal.sv" \
    "$source_root/target/pocket/pocket_video_out.sv" "$source_root/rtl/upstream/composite_decoder.sv" \
  "$project_root/tests/dpram_model.sv" \
    "$source_root/platform/pocket/common.v" "$project_root/tests/tv_signal_tb.sv" \
    > "$out/compile.log" 2>&1
"$out/obj/Vtv_signal_tb" > "$out/run.log" 2>&1
cat "$out/run.log"
