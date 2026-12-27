#!/usr/bin/env bash
# Compile LuniDesign units with FPC (lazbuild overwrites luni_design.pas with an empty driver).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lazarus-fpc-paths.sh
source "$ROOT/scripts/lazarus-fpc-paths.sh"
# shellcheck source=lazarus-ide-unit-paths.sh
source "$ROOT/scripts/lazarus-ide-unit-paths.sh"

if [[ -z "${FPC:-}" ]]; then
  FPC=/usr/bin/fpc
  [[ -x "$FPC" ]] || FPC="$(command -v fpc)"
fi
[[ -n "$FPC" ]] || { echo "lazarus-compile-design: fpc not found" >&2; exit 1; }

"$ROOT/scripts/gen-lunilib-pas.sh"

OUT="$ROOT/packages/luni_design/lib/x86_64-linux"
COMP_LIB="$ROOT/packages/luni_components/lib/x86_64-linux"
LUNI_LIB="$ROOT/lib/x86_64-linux"
mkdir -p "$OUT"

FPC_CFG="${LUNI_FPC_SYSTEM_CFG:-/etc/fpc.cfg}"
FPC_EXTRA=(-n)
if [[ -f "$FPC_CFG" ]]; then
  FPC_EXTRA=(-n "@$FPC_CFG")
fi

FPC_BASE=(
  "${FPC_EXTRA[@]}"
  -Mobjfpc -O1 -Scghi
  "${LUNI_LAZ_IDE_FPC_PATHS[@]}"
  "${LUNI_FPC_UNIT_PATHS[@]}"
  -Fu"$ROOT/packages/luni_components"
  -Fu"$ROOT/packages/luni_design"
  -Fu"$COMP_LIB"
  -Fu"$LUNI_LIB"
  -FU"$OUT"
)

compile_unit() {
  local src="$1"
  echo "[lazarus-compile-design] $src"
  "$FPC" "${FPC_BASE[@]}" "$src"
}

compile_unit "$ROOT/packages/luni_components/luni_fm_stream.pas"
compile_unit "$ROOT/packages/luni_design/luni_design_canvas.pas"
compile_unit "$ROOT/packages/luni_design/luni_ide_wizard.pas"
compile_unit "$ROOT/packages/luni_design/luni_control_editor.pas"
compile_unit "$ROOT/packages/luni_design/luni_design_reg.pas"
compile_unit "$ROOT/packages/luni_design/luni_design.pas"

if [[ ! -f "$OUT/luni_design_reg.ppu" ]]; then
  echo "lazarus-compile-design: luni_design_reg.ppu missing" >&2
  exit 1
fi
echo "[lazarus-compile-design] OK"