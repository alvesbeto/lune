# Luni

**English** · [Português (Brasil)](README.pt-BR.md)

Luni is a **native Free Pascal UI framework** — a full port of [anomalyco/rune](https://github.com/anomalyco/rune) driven by [pascal-anything](https://github.com/alvesbeto/pascal-anything) differential gates. It targets **Free Pascal / Lazarus** (`fpc`, `{$mode objfpc}{$H+}`) with **zero LCL inside the framework core**: rendering is GPU- or CPU-backed (OpenGL/Vulkan + `luni_ref`), windowing is X11/Wayland/Win32-native, and the declarative `TEl` runtime mirrors Rune’s element tree.

An optional [`packages/luni_lcl`](packages/luni_lcl/) adapter lets existing Lazarus LCL apps host Luni surfaces; the framework itself is not built on `Forms`, `Controls`, or `.lfm` files.

## Why Luni

| | [Rune](https://github.com/anomalyco/rune) | Luni |
|---|---|---|
| Language | Rust / wgpu | Object Pascal (FPC) |
| Verification | Cargo tests | **`pascal-anything gate`** + `tests/test_luni.lpr` |
| Headless demos | `kit-gallery`, `--snap` | `bin/kit_gallery`, `--scene`, `--snap` |
| Upstream sync | — | `PLAN.md` from `pascal-anything analyze` (Rune `@4b25a52b` at last refresh) |

Parity is **proven where bridged**: **32 `GATE PASS` units**, **722 replay cases**, **116** E2E test groups, plus GPU kit-gallery floors in [`perf/kit-gallery-parity/baseline.json`](perf/kit-gallery-parity/baseline.json). Wider Rune surface area remains **PART** until each slice is bridged and gated — see [Spec 09](.agents/rules/specs/09-parity-matrix-and-pascal-anything-gates.md).

## Highlights (~61 `src/` units, ~26k LOC)

- **Core & motion** — OKLCH/sRGB color, gradients, `TLiveFloat`, springs, easing, gestures, keyframes, loops (`src/core/`, `src/motion/`).
- **Layout & text** — Flex/grid layout, 9-slot measure cache, BiDi, FreeType + HarfBuzz shaping with variable-font `wght`/`opsz` (`src/taffy/`, `src/text/`).
- **Render & GPU** — 128-byte `TLuniInstance` ABI, OpenGL 3.3 uber renderer, Vulkan SPIR-V path, CPU reference rasterizer (`src/render/`, `src/gpu/`).
- **Runtime** — `TEl` builders, pointer/keyboard/touch pipelines, virtual lists, clipboard, a11y export (`src/runtime/`, `src/tooling/`).
- **Kit** — 26 `Kit*` components; `examples/kit_gallery` story IDs aligned with Rune (`ui-switch--basic`, etc.).
- **Ecosystem** — i18n, edit, spell, FX, Mermaid, notify, knobs, media, perf, `bin/luni` CLI.

Latest core additions: **`luni_core_blend_mode`** (ten premul GPU blend modes) and **`luni_core_color_matrix`** (W3C/CSS filter matrices; **`TEl.ColorMatrix`**, **`Grayscale` / `Saturate` / …** compose like Rune and inherit **`child.then(ancestor)`** in `luni_runtime`). Layer compositing in `luni_ref` decodes Rune-style `params[0]` blend flags on `lkLayer` records.

## Requirements

- Free Pascal **3.2.2+** (`fpc`, `ppcx64`)
- Linux: X11/GLX or Wayland client libs for interactive apps; `DISPLAY` for GPU headless snaps
- Optional: [`pascal-anything`](https://github.com/alvesbeto/pascal-anything) **0.3.27+** for gates and `PLAN.md` refresh

## Build & run

```bash
./build.sh
./bin/test_luni
./bin/luni doctor
./bin/hello --tree
./bin/hello --snap hello.ppm --scene on

./bin/kit_gallery --list-scenes
./bin/kit_gallery --scene ui-switch--basic --size 720x300 --snap switch.ppm --dark --frames 1
# default --snap uses OpenGL GLX pbuffer; CPU reference: --snap-cpu
```

### Parity tooling (kit gallery)

```bash
# Rune reference snap (GPU; from sibling rune clone)
WGPU_BACKEND=gl ../rune/target/release/kit-gallery \
  --scene ui-switch--basic --theme dark --size 720x300 --snap rune.png

python3 scripts/luni-kit-gallery-compare.py --update-baseline  # GPU snaps; manifest-driven scenes
./scripts/luni-kit-gallery-gate.sh             # DISPLAY + Rune kit-gallery; regress vs baseline.json

pascal-anything log .                          # audit all differential bridges
pascal-anything analyze ../rune -o PLAN.md     # refresh port order after upstream updates
```

Scene list: [`perf/kit-gallery-parity/scenes.json`](perf/kit-gallery-parity/scenes.json) (**15** ids; **Luni vs live Rune** only).

**Rune `demo/` goldens (115 PNGs):** not used by the gate above. Compare Luni GPU snaps to committed references:

```bash
python3 scripts/luni-rune-demo-parity.py --compare   # → perf/rune-demo-parity/report.json
python3 scripts/luni-rune-demo-parity.py --inventory-only
```

See [`perf/rune-demo-parity/manifest-rules.md`](perf/rune-demo-parity/manifest-rules.md). Today only **18** demo images have a Luni snap mapping; the rest (fx, text, opencode, shell, tree, …) are inventory-only until ported.

## Project layout

| Path | Role |
|------|------|
| [`src/`](src/) | Framework (FCL-only core) |
| [`pascal/`](pascal/) | `pascal-anything` bridges and `cases.jsonl` |
| [`examples/`](examples/) | `hello`, `kit_gallery` |
| [`packages/luni_lcl/`](packages/luni_lcl/) | Optional LCL host surface |
| [`.agents/rules/`](.agents/rules/) | SDD specs, ADRs, parity matrix |
| [`luni.lpk`](luni.lpk) | Lazarus package (no LCL dependency) |

## Contributing / port workflow

1. `pascal-anything analyze <rune-repo> -o PLAN.md`
2. `pascal-anything bridge <rune-repo> <unit> --out pascal/luni_*_pas --end-state replace`
3. Implement `src/port.pas`, record cases, `build` → `diff` → **`gate`** → `enable`
4. Lift into `src/` and update [Spec 09](.agents/rules/specs/09-parity-matrix-and-pascal-anything-gates.md).

Governance: [AGENTS.md](AGENTS.md) and [`.agents/rules/index.md`](.agents/rules/index.md).

## Translations

| Language | File |
|----------|------|
| English (default) | This file |
| Português (Brasil) | [README.pt-BR.md](README.pt-BR.md) |

More locales can be added as `README.<locale>.md` and linked from the header above.