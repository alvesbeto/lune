#!/usr/bin/env bash
# Fix ~/.lazarus when LuniDesign is marked for IDE install but the package cannot load
# (Lazarus shows: "Incapaz de abrir o pacote LuniDesign").
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lazarus-pkg-links.sh
source "$(dirname "$0")/lazarus-pkg-links.sh"
PCP="${LAZARUS_PRIMARY_CONFIG_PATH:-${LAZARUS_PCP:-$HOME/.lazarus}}"
[[ -d "$PCP" ]] || { echo "lazarus-repair-ide-state: config not found: $PCP" >&2; exit 1; }

MISC="$PCP/miscellaneousoptions.xml"
STATIC="$PCP/staticpackages.inc"
PKG="$PCP/packagefiles.xml"
IDEMAKE="$PCP/idemake.cfg"

repair_misc_auto_install() {
  [[ -f "$MISC" ]] || return 0
  python3 - "$MISC" <<'PY'
import sys, xml.etree.ElementTree as ET
path = sys.argv[1]
tree = ET.parse(path)
root = tree.getroot()
removed = False
for misc in root.iter("MiscellaneousOptions"):
    for blo in misc.iter("BuildLazarusOptions"):
        for static in blo.findall("StaticAutoInstallPackages"):
            items = [el for el in list(static) if el.tag.startswith("Item")]
            keep = []
            for el in items:
                val = el.get("Value", "")
                if val == "LuniDesign":
                    removed = True
                    static.remove(el)
                else:
                    keep.append(el)
            if removed:
                static.set("Count", str(len(keep)))
if removed:
    tree.write(path, encoding="UTF-8", xml_declaration=True)
    print(f"[repair] Removed LuniDesign from StaticAutoInstallPackages in {path}")
PY
}

repair_static_inc() {
  [[ -f "$STATIC" ]] || return 0
  if grep -q 'luni_design' "$STATIC"; then
    sed -i '/^[[:space:]]*luni_design,/d' "$STATIC"
    echo "[repair] Removed luni_design from $STATIC"
  fi
}

repair_idemake_luni_paths() {
  [[ -f "$IDEMAKE" ]] || return 0
  if grep -qi 'luni_design' "$IDEMAKE"; then
    sed -i '\|luni_design|d' "$IDEMAKE"
    echo "[repair] Removed LuniDesign paths from idemake.cfg"
  fi
}

remove_broken_luni_lib_dirs() {
  if [[ -d "$PCP/lib/LuniDesign" ]] && [[ ! -d "$PCP/lib/LuniDesign/lib" ]]; then
    rm -rf "$PCP/lib/LuniDesign"
    echo "[repair] Removed stub LuniDesign cache under ~/.lazarus/lib"
  fi
}

# Failed --build-ide leaves a custom lazarus under ~/.lazarus/bin; startlazarus prefers it
# and still expects LuniDesign .lpk paths → dummy-package dialog.
rollback_partial_ide_binary() {
  local bin="$PCP/bin/lazarus"
  [[ -x "$bin" ]] || return 0
  if grep -q 'luni_design' "$PCP/staticpackages.inc" 2>/dev/null \
    && grep -q 'LuniDesign\.lpk' "$PCP/packagefiles.xml" 2>/dev/null; then
    return 0
  fi
  local bak="$PCP/bin/lazarus.before-luni-rebuild"
  if [[ -f "$bak" ]]; then
    rm -f "$bin"
    echo "[repair] Removed partial IDE binary (backup already exists at $bak)."
    return 0
  fi
  mv -f "$bin" "$bak"
  echo "[repair] Moved partial IDE binary aside -> $bak (startlazarus will use system Lazarus)."
}

remove_stale_pkg_link() {
  [[ -f "$PKG" ]] || return 0
  python3 - "$PKG" "$ROOT" <<'PY'
import sys
from xml.etree import ElementTree as ET
path, root_repo = sys.argv[1], sys.argv[2]
tree = ET.parse(path)
root = tree.getroot()
removed = []
for links in root.findall("UserPkgLinks"):
    items = [el for el in list(links) if el.tag.startswith("Item")]
    keep = []
    for el in items:
        name_el = el.find("Name")
        fn_el = el.find("Filename")
        name = name_el.get("Value", "") if name_el is not None else ""
        fn = fn_el.get("Value", "") if fn_el is not None else ""
        drop = False
        if name == "Luni" and fn.endswith("luni.lpk"):
            drop = True
        if drop:
            links.remove(el)
            removed.append(name)
        else:
            keep.append(el)
    if keep:
        links.set("Count", str(len(keep)))
if removed:
    tree.write(path, encoding="UTF-8", xml_declaration=True)
    print("[repair] Removed stale package links:", ", ".join(removed))
PY
}

ensure_pkg_links() {
  # lazbuild --add-package-link often persists only Lunilib; write all .lpk paths directly.
  luni_upsert_user_pkg_links "$PCP" "$ROOT"
}

echo "[lazarus-repair-ide-state] Config: $PCP"
repair_misc_auto_install
repair_static_inc
repair_idemake_luni_paths
remove_broken_luni_lib_dirs
rollback_partial_ide_binary
remove_stale_pkg_link
ensure_pkg_links
echo "[lazarus-repair-ide-state] Done. Start Lazarus, then run:"
echo "  LUNI_LAZARUS_REBUILD_IDE=1 $ROOT/scripts/lazarus-install-ide.sh"