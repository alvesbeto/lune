#!/usr/bin/env bash
# -Fu paths for design-time units (LCL + IDE). Source: LAZARUS_DIR, widgetset gtk2.
if [[ -z "${LAZARUS_DIR:-}" ]]; then
  if [[ -x /usr/lib/lazarus/4.4/lazbuild ]]; then
    LAZARUS_DIR=/usr/lib/lazarus/4.4
  else
    LAZARUS_DIR="$(dirname "$(dirname "$(command -v lazbuild)")")"
  fi
fi
LAZ_IDE_WIDGETSET="${LAZ_IDE_WIDGETSET:-gtk2}"
LUNI_LAZ_IDE_FPC_PATHS=(
  -Fu"$LAZARUS_DIR/components/buildintf/units/x86_64-linux"
  -Fu"$LAZARUS_DIR/lcl/units/x86_64-linux/${LAZ_IDE_WIDGETSET}"
  -Fu"$LAZARUS_DIR/lcl/units/x86_64-linux"
  -Fu"$LAZARUS_DIR/components/lazutils/lib/x86_64-linux"
  -Fu"$LAZARUS_DIR/components/lazutils/lib/x86_64-linux-${LAZ_IDE_WIDGETSET}"
  -Fu"$LAZARUS_DIR/packager/units/x86_64-linux"
  -Fu"$LAZARUS_DIR/packager/registration"
  -Fu"$LAZARUS_DIR/components/ideintf/units/x86_64-linux/${LAZ_IDE_WIDGETSET}"
  -Fu"$LAZARUS_DIR/components/codetools/units/x86_64-linux-${LAZ_IDE_WIDGETSET}"
  -Fu"$LAZARUS_DIR/components/debuggerintf/lib/x86_64-linux-${LAZ_IDE_WIDGETSET}"
  -Fu"$LAZARUS_DIR/components/lazcontrols/lib/x86_64-linux-${LAZ_IDE_WIDGETSET}"
  -Fu"$LAZARUS_DIR/components/synedit/units/x86_64-linux-${LAZ_IDE_WIDGETSET}"
  -Fu"$LAZARUS_DIR/components/lclbase/lib/x86_64-linux-${LAZ_IDE_WIDGETSET}"
)