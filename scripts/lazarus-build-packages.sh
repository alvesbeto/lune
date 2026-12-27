#!/usr/bin/env bash
# Build Lazarus runtime packages via FPC (avoids lazbuild overwriting package drivers).
# Design-time: use Lazarus IDE / lazbuild on luni_design.lpk after this script.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lazarus-fpc-paths.sh
source "$ROOT/scripts/lazarus-fpc-paths.sh"
# shellcheck source=lazarus-ide-unit-paths.sh
source "$ROOT/scripts/lazarus-ide-unit-paths.sh"
if [[ -z "${FPC:-}" ]]; then
  if [[ -x /usr/bin/fpc ]]; then
    FPC=/usr/bin/fpc
  else
    FPC="$(command -v fpc)"
  fi
fi
[[ -n "$FPC" ]] || { echo "fpc not found" >&2; exit 1; }

"$ROOT/scripts/gen-lunilib-pas.sh"
mkdir -p "$ROOT/lib/x86_64-linux" "$ROOT/packages/luni_components/lib/x86_64-linux"

echo "[lazarus] compiling Lunilib (lunilib.pas → lib/x86_64-linux)…"
"$FPC" -Mobjfpc -O1 -Scghi \
  "${LUNI_FPC_UNIT_PATHS[@]}" \
  -FU"$ROOT/lib/x86_64-linux" \
  "$ROOT/lunilib.pas"

echo "[lazarus] compiling LuniComponents…"
"$FPC" -Mobjfpc -O1 -Scghi \
  -FU"$ROOT/packages/luni_components/lib/x86_64-linux" \
  "${LUNI_FPC_UNIT_PATHS[@]}" \
  -Fu"$ROOT/lib/x86_64-linux" \
  -Fu"$ROOT/packages/luni_components" \
  "$ROOT/packages/luni_components/luni_components.pas"

# LuniDesign needs the full Lazarus IDE unit tree (LazarusIDEIntf, etc.).
# lazbuild from CLI often compiles only the empty 12-line stub — use the IDE instead.
echo "[lazarus] LuniDesign: compile/install in Lazarus (not via CLI lazbuild)."
echo "  → ./scripts/gen-lunilib-pas.sh  (restores luni_design.pas from packaging/lazarus/)"
echo "  → Package → Open → packages/luni_design/luni_design.lpk → Compile → Install → Rebuild IDE"
if [[ "${LUNI_LAZBUILD_DESIGN:-0}" == 1 ]]; then
  if [[ -z "${LAZARUS_DIR:-}" ]] && [[ -x /usr/lib/lazarus/4.4/lazbuild ]]; then
    LAZARUS_DIR=/usr/lib/lazarus/4.4
  fi
  if [[ -n "${LAZARUS_DIR:-}" ]] && [[ -x "${LAZARUS_DIR}/lazbuild" ]]; then
    echo "[lazarus] LUNI_LAZBUILD_DESIGN=1: trying lazbuild (may only build the package driver)…"
    "$ROOT/scripts/gen-lunilib-pas.sh"
    "${LAZARUS_DIR}/lazbuild" --lazarusdir="$LAZARUS_DIR" --build-all \
      "$ROOT/packages/luni_design/luni_design.lpk" || true
  fi
fi

"$ROOT/scripts/verify-lazarus-packages.sh"