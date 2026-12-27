#!/usr/bin/env bash
# Exit 0 when LuniDesign is built into the IDE and wizard template is on disk.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PCP="${LAZARUS_PRIMARY_CONFIG_PATH:-${LAZARUS_PCP:-$HOME/.lazarus}}"
ARCH="$(uname -m | sed 's/aarch64/arm64/;s/x86_64/x86_64/')"
fail=0

check() {
  if [[ "$1" -eq 0 ]]; then
    echo "OK: $2"
  else
    echo "FAIL: $2" >&2
    fail=1
  fi
}

if grep -q 'luni_design' "$PCP/staticpackages.inc" 2>/dev/null; then rc=0; else rc=1; fi
check "$rc" "LuniDesign in staticpackages.inc (linked into IDE)"
if grep -q 'LuniDesign' "$PCP/miscellaneousoptions.xml" 2>/dev/null; then rc=0; else rc=1; fi
check "$rc" "LuniDesign in StaticAutoInstallPackages"
if test -f "$ROOT/packages/luni_design/lib/$ARCH-linux/luni_design_reg.ppu"; then rc=0; else rc=1; fi
check "$rc" "luni_design_reg.ppu compiled"
if test -f "$ROOT/packages/luni_components/lib/$ARCH-linux/luni_button.ppu"; then rc=0; else rc=1; fi
check "$rc" "LuniComponents runtime units compiled"
if test -x "$PCP/bin/lazarus"; then rc=0; else rc=1; fi
check "$rc" "rebuilt IDE binary exists"
wizard_ok=0
if strings "$PCP/bin/lazarus" 2>/dev/null | grep -q 'LuniApplicationProject'; then
  wizard_ok=1
elif compgen -G "$PCP/bin/link"*.res >/dev/null 2>&1; then
  newest="$(ls -t "$PCP"/bin/link*.res 2>/dev/null | head -1)"
  if [[ -n "$newest" ]] && grep -q 'luni_ide_wizard' "$newest" 2>/dev/null; then
    wizard_ok=1
  fi
fi
if [[ "$wizard_ok" == 1 ]]; then rc=0; else rc=1; fi
check "$rc" "wizard (Luni Application) linked into IDE build"
if test -f "$PCP/project_templates/luni_application/project1.lpi"; then rc=0; else rc=1; fi
check "$rc" "Luni Application template in ~/.lazarus/project_templates"
if test -f "$PCP/ide/project_templates/luni_application/project1.lpi"; then rc=0; else rc=1; fi
check "$rc" "template symlink ~/.lazarus/ide/project_templates/luni_application"
if grep -q 'LuniDesign\.lpk' "$PCP/packagefiles.xml" 2>/dev/null; then rc=0; else rc=1; fi
check "$rc" "UserPkgLinks points at LuniDesign.lpk"

exit "$fail"