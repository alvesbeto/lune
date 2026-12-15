#!/usr/bin/env bash
# Visual parity gate: Luni examples/kit_gallery isolated stories vs Rune kit-gallery.
# Requires: ./build.sh, Rune kit-gallery release binary, pillow+numpy.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNE_BIN="${RUNE_KIT_GALLERY:-$ROOT/../rune/target/release/kit-gallery}"
if [[ ! -x "$ROOT/bin/kit_gallery" ]]; then
  echo "missing $ROOT/bin/kit_gallery — run ./build.sh" >&2
  exit 1
fi
if [[ ! -f "$RUNE_BIN" ]]; then
  echo "skip kit-gallery gate: Rune binary not found at $RUNE_BIN" >&2
  echo "build: cargo build -p kit-gallery --release --manifest-path $ROOT/../rune/Cargo.toml" >&2
  exit 0
fi
export RUNE_KIT_GALLERY="$RUNE_BIN"
export LUNI_KIT_GALLERY="$ROOT/bin/kit_gallery"
# Rune: WGPU/OpenGL (lavapipe). Luni: GLX pbuffer + TLuniGlUberRenderer.
export WGPU_BACKEND="${WGPU_BACKEND:-gl}"
if [[ -z "${DISPLAY:-}" ]]; then
  echo "kit-gallery gate needs DISPLAY for Luni GLX GPU snaps (e.g. Xvfb :99 or local X)" >&2
  exit 1
fi
python3 "$ROOT/scripts/luni-kit-gallery-compare.py" --gate
python3 "$ROOT/scripts/luni-rune-demo-parity.py" --compare --gate