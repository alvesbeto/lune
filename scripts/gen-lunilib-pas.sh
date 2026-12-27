#!/usr/bin/env bash
# Regenerate Lazarus package main sources from templates (prevents empty stubs).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PACK="$ROOT/packaging/lazarus"
install -m 0644 "$PACK/lunilib.driver.pas" "$ROOT/lunilib.pas"
install -m 0644 "$PACK/luni_components.driver.pas" "$ROOT/packages/luni_components/luni_components.pas"
install -m 0644 "$PACK/luni_design.driver.pas" "$ROOT/packages/luni_design/luni_design.pas"