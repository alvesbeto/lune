---
description: Spec 09 — Matriz de paridade Rune vs Luni e registro de gates do pascal-anything.
alwaysApply: false
---

# Spec 09: Matriz de Paridade & Gates `pascal-anything`

## Legenda de Status

| Código | Significado |
|:---:|:---|
| **OK** | Portado em Pascal puro, coberto por teste e com `pascal-anything gate` em `GATE PASS` |
| **PART** | Núcleo implementado e compilando; sub-recursos avançados pendentes |
| **SPEC** | Especificado no SDD e mapeado em `PLAN.md`; aguardando ponte/implementação |
| **N/A** | Específico de ecossistema Rust (ex.: `linkme` `rune-register`, `Cargo.toml` pins) |

## Pontes `pascal-anything` Ativas

| Crate / Unit Upstream (`rune/...`) | Ponte (`pascal/...`) | Unit Integrada (`src/...`) | End-State | Gate | Enabled |
|---|---|---|---|---|---|
| `crates/rune-motion/src/easing.rs` | `pascal/luni_motion_easing_pas` | `src/motion/luni_motion_easing.pas` | `replace` | **PASS (100/100)** | `true` |
| `crates/rune-motion/src/spring.rs` | `pascal/luni_motion_spring_pas` | `src/motion/luni_motion_spring.pas` | `replace` | **PASS (36/36)** | `true` |
| `crates/rune-core/src/color.rs` | `pascal/luni_core_color_pas` | `src/core/luni_core_color.pas` | `replace` | **PASS (16/16)** | `true` |
| `crates/rune-taffy/src/lib.rs` | `pascal/luni_taffy_pas` | `src/taffy/luni_taffy.pas` | `replace` | **PASS (3/3)** | `true` |
| `crates/rune-image/src/place.rs` | `pascal/luni_image_place_pas` | `src/image/luni_image_place.pas` | `replace` | **PASS (7/7)** | `true` |
| `crates/rune-image/src/shelf.rs` | `pascal/luni_image_shelf_pas` | `src/image/luni_image_shelf.pas` | `replace` | **PASS (3/3)** | `true` |
| `crates/rune-text/src/measure.rs` | `pascal/luni_text_layout_pas` | `src/text/luni_text_layout.pas` | `replace` | **PASS (3/3)** | `true` |
| `crates/rune-staging/src/buffer.rs` | `pascal/luni_staging_buffer_pas` | `src/gpu/luni_staging.pas` | `replace` | **PASS (9/9)** | `true` |
| `crates/rune-edit/src/history.rs` | `pascal/luni_edit_pas` | `src/edit/luni_edit.pas` | `replace` | **PASS (4/4)** | `true` |
| `crates/rune-motion/src/gesture.rs` | `pascal/luni_motion_gesture_pas` | `src/motion/luni_motion_gesture.pas` | `replace` | **PASS (8/8)** | `true` |
| `crates/rune-core/src/shape/triangulate.rs` | `pascal/luni_core_shape_pas` | `src/core/luni_core_shape.pas` | `replace` | **PASS (8/8)** | `true` |

## Métricas de cobertura (comparativo Rune vs Luni, 2026-12-03)

| Métrica | Rune (`anomalyco/rune`) | Luni (este repositório) |
|---:|---|---|
| Crates no workspace | 26 | — (1 pacote `src/` integrado) |
| Arquivos `.rs` | ~3 357 | 0 (port Pascal) |
| Units Pascal em `src/` | — | 25 (≈8 233 LOC) |
| Pontes `pascal-anything` com **GATE PASS** | — | **11** |
| Casos comportamentais em `cases.jsonl` (soma) | ordem de **milhares** (testes de integração só em `rune/tests/integration/`: 124 módulos) | **197** casos gravados/replay |
| Definição de “port concluído” | testes Rust + CI upstream | `pascal-anything gate` por unit (espelho de [pascal-anything](https://github.com/alvesbeto/pascal-anything) / cultura rust-anything) |

Paridade **total** ainda não existe: o upstream é ~1 M+ LOC; o Luni entrega um **núcleo vertical F0–F2 parcial** com prova comportamental só nas 11 units da tabela acima. O restante está **PART** (compila e cobre demos) ou **SPEC** (mapeado no SDD, sem ponte).

## Matriz Geral por Crate do Rune

| Crate Upstream | Subsistema Luni | Status | Observações |
|---|---|---|---|
| `rune-motion` | `src/motion/` | **PART** | `Spring`, `Layer`, `Easing`, `Gesture` (`GestureProject`, `RubberBand`, `VelocityTracker`), `Vec2`/`Rect`/`Color` OKLab, `TAnimationStore` |
| `rune-core` | `src/core/` | **PART** | `Color` (linear sRGB, OKLCH, P3, Hex, Mix, Brightness), `Tok`, `Machine` (`Seq`/`Attempt`) |
| `rune-taffy` | `src/taffy/` | **PART** | `CompactStyle`, `LayoutStore`, Flexbox (`Row`/`Col`, `Center`, `Gap`, `Padding`, `Grow`, `Absolute`, `MeasureFunc`) |
| `rune-image` | `src/image/` | **PART** | `ImageRect`, `ScaledDimensions`, `DownsampleRgbaLinear`, `TShelves`, `TLuniImageAtlas`, codecs PNG/JPEG/BMP e exportação PNG |
| `rune-text` | `src/text/` | **PART** | `MeasureTextLines`, `TLuniTextSystem` com Fontconfig + FreeType (`libfreetype.so.6`), atlas R8 em `TShelves`, fallback 8×8 |
| `rune-ref` | `src/render/luni_ref.pas` | **PART** | SDF rounded rects, borders, glifos R8 FreeType + fallback, `lkImage` bilinear/nearest, saída PNG e PPM |
| `rune` (`el`, `runtime`, `tooling`) | `src/runtime/`, `src/tooling/`, `src/luni.pas` | **PART** | `TEl` + `TLuniTx`/`TLuniDrag`: `OnPressTx`, `OnKeyTx` (consume), `OnDrag` (Down/Move/Up + `Data`), `OnFocusChange`; `TLuniRuntime` (`Measure -> Apply -> StepMotion -> Build`, captura de ponteiro, `Pressing`); `--tree`, `--snap`, `--tap`, `--scene` — **sem ponte `pascal-anything` ainda** (coberto por `tests/test_luni.lpr`) |
| `rune-staging` / `rune-gpu` | `src/gpu/luni_staging.pas`, `luni_gpu_gl.pas` | **PART** | `PaddedRowBytes` (256B), `NextCapPow2`, `TLuniGlUberRenderer` (OpenGL 3.3 Core: `lkRect`, `lkShadow`, `lkGradient`, `lkGlyph` R8, `lkImage` RGBA8) |
| `rune` (`window`, `platform`) | `src/platform/luni_window_x11.pas` | **PART** | Janela nativa X11 + GLX sem LCL (`MotionNotify`, `ButtonPress`/`Release` incl. wheel `Button4`/`Button5`, `XLookupString` `KeyPress`, `ConfigureNotify`, `--window-frames`) |
| `rune-edit` | `src/edit/luni_edit.pas` | **PART** | `TLuniTextEdit` UTF-8, seleção, cursor, undo/redo (128 passos) |
| `rune-kit` | `src/kit/luni_kit.pas` | **PART** | `KitCard`, `KitBadge`, `KitButton`, `KitSwitch`, `KitCheckbox`, `KitSlider`, `KitTabItem`, `KitScrollArea`, `KitTextInput` + `examples/kit_gallery` |
| `rune-fx` / `rune-light` / `rune-knobs` | `src/fx/`, `src/light/`, `src/knobs/` | **SPEC** | Spec 08 |
| `rune-media` / `rune-i18n` / `rune-notify` / `procwatch` / `rune-perf` | `src/media/`, `src/i18n/`, `src/notify/`, `src/perf/` | **SPEC** | Spec 08 |
| `rune-cli` | `src/cli/luni_cli.lpr` (`bin/luni`) | **PART** | `luni doctor`, `luni new <dir>`, `luni version`, `luni help` |
| `rune-register` / `rune-mac` / `rune-psychoscript` | `src/platform/` / scripts | **SPEC / N/A** | Spec 00, 07 |
