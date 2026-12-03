#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$ROOT/bin" "$ROOT/lib"

FPC_FLAGS=(
  -O2
  -FE"$ROOT/bin"
  -FU"$ROOT/lib"
  -Fu"$ROOT/src"
  -Fu"$ROOT/src/core"
  -Fu"$ROOT/src/motion"
  -Fu"$ROOT/src/taffy"
  -Fu"$ROOT/src/image"
  -Fu"$ROOT/src/text"
  -Fu"$ROOT/src/edit"
  -Fu"$ROOT/src/render"
  -Fu"$ROOT/src/gpu"
  -Fu"$ROOT/src/platform"
  -Fu"$ROOT/src/runtime"
  -Fu"$ROOT/src/kit"
  -Fu"$ROOT/src/tooling"
  -Fu"$ROOT/src/highlights"
  -Fu"$ROOT/src/spell"
  -Fu"$ROOT/src/i18n"
  -Fu"$ROOT/src/fx"
  -Fu"$ROOT/src/mermaid"
  -Fu"$ROOT/src/notify"
  -Fu"$ROOT/src/perf"
  -Fu"$ROOT/src/media"
  -Fu"$ROOT/src/knobs"
)

echo "[luni] building tests..."
fpc "${FPC_FLAGS[@]}" "$ROOT/tests/test_luni.lpr"

echo "[luni] building examples/hello..."
fpc "${FPC_FLAGS[@]}" "$ROOT/examples/hello/hello.lpr"

echo "[luni] building examples/kit_gallery..."
fpc "${FPC_FLAGS[@]}" "$ROOT/examples/kit_gallery/kit_gallery.lpr"

echo "[luni] building src/cli/luni_cli..."
fpc "${FPC_FLAGS[@]}" -o"$ROOT/bin/luni" "$ROOT/src/cli/luni_cli.lpr"

echo "[luni] build complete -> $ROOT/bin"
