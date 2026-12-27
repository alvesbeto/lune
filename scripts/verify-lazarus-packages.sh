#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
err() { echo "verify-lazarus-packages: $*" >&2; exit 1; }

[[ $(wc -l <"$ROOT/src/luni.pas") -gt 200 ]] || err "src/luni.pas too short (facade corrupted?)"

if [[ -f "$ROOT/luni.pas" ]]; then
  err "forbidden root luni.pas present — remove it (see docs/lazarus-packages.md)"
fi

grep -q 'uses' "$ROOT/packaging/lazarus/lunilib.driver.pas" || err "missing lunilib driver template"
[[ -f "$ROOT/lib/x86_64-linux/luni.ppu" ]] || err "run scripts/lazarus-build-packages.sh (no luni.ppu)"
[[ -f "$ROOT/packages/luni_components/lib/x86_64-linux/luni_form_runtime.ppu" ]] \
  || err "LuniComponents incomplete (no luni_form_runtime.ppu)"

echo "verify-lazarus-packages: OK"