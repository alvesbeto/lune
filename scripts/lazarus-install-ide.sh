#!/usr/bin/env bash
# Register Luni packages in Lazarus and rebuild the IDE (design-time install from zero).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lazarus-pkg-links.sh
source "$(dirname "$0")/lazarus-pkg-links.sh"
INSTALLER_DIR="$ROOT/installer"
if [[ -f "$INSTALLER_DIR/luni-system-deps.sh" ]]; then
  # shellcheck source=../installer/luni-system-deps.sh
  source "$INSTALLER_DIR/luni-system-deps.sh"
fi

if [[ -z "${LAZARUS_DIR:-}" ]]; then
  if [[ -x /usr/lib/lazarus/4.4/lazbuild ]]; then
    LAZARUS_DIR=/usr/lib/lazarus/4.4
  else
    LAZARUS_DIR="$(dirname "$(dirname "$(command -v lazbuild)")")"
  fi
fi
LAZARUS_DIR="$(cd "$LAZARUS_DIR" && pwd)"
LAZBUILD="$LAZARUS_DIR/lazbuild"
[[ -x "$LAZBUILD" ]] || LAZBUILD="$(command -v lazbuild || true)"
[[ -n "$LAZBUILD" && -x "$LAZBUILD" ]] || { echo "lazarus-install-ide: lazbuild not found" >&2; exit 1; }

export LAZARUS_DIR
LAZ_IDE_WIDGETSET="${LAZ_IDE_WIDGETSET:-gtk2}"
REBUILD_IDE="${LUNI_LAZARUS_REBUILD_IDE:-1}"
FPC="${FPC:-/usr/bin/fpc}"
[[ -x "$FPC" ]] || FPC="$(command -v fpc || true)"
export FPC

LUNILIB_LPK="$ROOT/lunilib.lpk"
COMPONENTS_LPK="$ROOT/packages/luni_components/LuniComponents.lpk"
DESIGN_LPK="$ROOT/packages/luni_design/LuniDesign.lpk"
for f in "$LUNILIB_LPK" "$COMPONENTS_LPK" "$DESIGN_LPK"; do
  [[ -f "$f" ]] || { echo "lazarus-install-ide: missing $f" >&2; exit 1; }
done

echo "[lazarus-install-ide] Lazarus: $LAZARUS_DIR (widgetset=$LAZ_IDE_WIDGETSET)"
echo "[lazarus-install-ide] Runtime packages (FPC)..."
"$ROOT/scripts/lazarus-build-packages.sh"

lazbuild_common=(--lazarusdir="$LAZARUS_DIR" --widgetset="$LAZ_IDE_WIDGETSET" --cpu="$(uname -m | sed 's/aarch64/arm64/;s/x86_64/x86_64/')" --compiler="$FPC")

maybe_isolate_fpc_cfg() {
  FPC_CFG_RESTORE=""
  [[ -f "$HOME/.fpc.cfg" ]] || return 0
  if ! grep -qE 'fpc-\$fpcversion|/fpc-[0-9]' "$HOME/.fpc.cfg" 2>/dev/null; then
    return 0
  fi
  if [[ ! -f /etc/fpc.cfg ]]; then
    echo "[lazarus-install-ide] warn: ~/.fpc.cfg points at a custom FPC tree; install may fail without /etc/fpc.cfg." >&2
    return 0
  fi
  FPC_CFG_RESTORE="$(mktemp)"
  cp -a "$HOME/.fpc.cfg" "$FPC_CFG_RESTORE"
  cp /etc/fpc.cfg "$HOME/.fpc.cfg"
  echo "[lazarus-install-ide] Using /etc/fpc.cfg for IDE rebuild (restoring ~/.fpc.cfg after)."
}

restore_fpc_cfg() {
  [[ -n "${FPC_CFG_RESTORE:-}" && -f "$FPC_CFG_RESTORE" ]] || return 0
  mv -f "$FPC_CFG_RESTORE" "$HOME/.fpc.cfg"
  FPC_CFG_RESTORE=""
}

"$ROOT/scripts/gen-lunilib-pas.sh"

echo "[lazarus-install-ide] Register package links (Lunilib, LuniComponents, LuniDesign)..."
"$LAZBUILD" "${lazbuild_common[@]}" --add-package-link "$LUNILIB_LPK"
"$LAZBUILD" "${lazbuild_common[@]}" --add-package-link "$COMPONENTS_LPK"
"$LAZBUILD" "${lazbuild_common[@]}" --add-package-link "$DESIGN_LPK"
PCP="${LAZARUS_PRIMARY_CONFIG_PATH:-${LAZARUS_PCP:-$HOME/.lazarus}}"
luni_upsert_user_pkg_links "$PCP" "$ROOT"

maybe_isolate_fpc_cfg
trap restore_fpc_cfg EXIT

echo "[lazarus-install-ide] Compile LuniDesign (before IDE rebuild)..."
"$LAZBUILD" "${lazbuild_common[@]}" -B -r "$DESIGN_LPK"

IDE_REBUILD_OK=0
if [[ "$REBUILD_IDE" == 1 ]]; then
  GTK_MISSING=0
  if declare -f luni_gtk2_dev_missing >/dev/null 2>&1 && luni_gtk2_dev_missing; then
    GTK_MISSING=1
    if declare -f luni_try_install_apt_deps >/dev/null 2>&1 && luni_try_install_apt_deps; then
      echo "[lazarus-install-ide] Installed apt GTK dev packages (sudo)."
      GTK_MISSING=0
    else
      echo "[lazarus-install-ide] warn: GTK2 dev libraries missing — skipping IDE rebuild (avoids broken LuniDesign state)." >&2
    fi
  fi
  if [[ "$GTK_MISSING" == 1 ]]; then
    REPAIR="$ROOT/scripts/lazarus-repair-ide-state.sh"
    [[ -x "$REPAIR" ]] && LAZARUS_PRIMARY_CONFIG_PATH="$PCP" "$REPAIR" || true
    luni_upsert_user_pkg_links "$PCP" "$ROOT"
  else
    echo "[lazarus-install-ide] Building IDE with LuniDesign (this can take several minutes)..."
    if "$LAZBUILD" "${lazbuild_common[@]}" -B -r --build-ide --add-package "$DESIGN_LPK"; then
      IDE_REBUILD_OK=1
    else
      echo "[lazarus-install-ide] warn: IDE rebuild failed." >&2
      echo "[lazarus-install-ide] If the log mentions libgtk-x11-2.0, install dev packages:" >&2
      echo "  sudo apt install libgtk2.0-dev libgdk-pixbuf-2.0-dev" >&2
      echo "Then re-run: LUNI_LAZARUS_REBUILD_IDE=1 $ROOT/scripts/lazarus-install-ide.sh" >&2
      echo "Or in Lazarus: Package → Install/Uninstall packages → LuniDesign → Install → Rebuild IDE." >&2
    fi
  fi
else
  echo "[lazarus-install-ide] LUNI_LAZARUS_REBUILD_IDE=0: skipped IDE rebuild."
fi

trap - EXIT
restore_fpc_cfg

DESIGN_OK=0
if [[ -f "$ROOT/packages/luni_design/lib/x86_64-linux/luni_design_reg.ppu" ]]; then
  DESIGN_OK=1
  echo "[lazarus-install-ide] LuniDesign units OK."
elif [[ -f "$HOME/.lazarus/lib/LuniDesign/lib/x86_64-linux/luni_design_reg.ppu" ]]; then
  DESIGN_OK=1
  echo "[lazarus-install-ide] LuniDesign units OK (in ~/.lazarus/lib)."
fi

if [[ "$DESIGN_OK" != 1 ]]; then
  echo "[lazarus-install-ide] error: luni_design_reg.ppu not found — check lazbuild log above." >&2
  exit 1
fi

if [[ -f "$DESIGN_LPK" ]]; then
  luni_upsert_user_pkg_links "$PCP" "$ROOT"
fi

if [[ "$REBUILD_IDE" == 1 && "$IDE_REBUILD_OK" != 1 ]]; then
  REPAIR="$ROOT/scripts/lazarus-repair-ide-state.sh"
  if [[ -x "$REPAIR" ]]; then
    echo "[lazarus-install-ide] IDE rebuild failed — unmarking LuniDesign so Lazarus can start..."
    LAZARUS_PRIMARY_CONFIG_PATH="${LAZARUS_PRIMARY_CONFIG_PATH:-$HOME/.lazarus}" "$REPAIR" || true
  fi
  echo "[lazarus-install-ide] done (design package built; IDE rebuild still needed — see warnings above)."
  exit 2
fi

echo "[lazarus-install-ide] done."