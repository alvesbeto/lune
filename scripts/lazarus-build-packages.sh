#!/usr/bin/env bash
# Build Lazarus runtime packages via FPC (avoids lazbuild overwriting package drivers).
# Design-time: use Lazarus IDE / lazbuild on luni_design.lpk after this script.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lazarus-fpc-paths.sh
source "$ROOT/scripts/lazarus-fpc-paths.sh"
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

if [[ -z "${LAZARUS_DIR:-}" ]] && [[ -x /usr/lib/lazarus/4.4/lazbuild ]]; then
  LAZARUS_DIR=/usr/lib/lazarus/4.4
fi
if [[ -n "${LAZARUS_DIR:-}" ]] && [[ -x "${LAZARUS_DIR}/lazbuild" ]]; then
  LAZBUILD="$LAZARUS_DIR/lazbuild"
elif command -v lazbuild >/dev/null; then
  LAZBUILD="$(command -v lazbuild)"
  if [[ -f "$LAZBUILD" ]]; then
    LAZARUS_DIR="$(cd "$(dirname "$LAZBUILD")/.." && pwd)"
  fi
fi
if [[ -n "${LAZBUILD:-}" ]] && [[ -x "$LAZBUILD" ]]; then
    echo "[lazarus] lazbuild LuniDesign (IDE package)…"
  "$ROOT/scripts/gen-lunilib-pas.sh"
    "$LAZBUILD" --lazarusdir="$LAZARUS_DIR" --build-all \
      "$ROOT/packages/luni_design/luni_design.lpk" || {
      echo "[warn] lazbuild luni_design failed — install LuniDesign from the IDE (see docs/lazarus-packages.md)" >&2
    }
  fi
fi

"$ROOT/scripts/verify-lazarus-packages.sh"