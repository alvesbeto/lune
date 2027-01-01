---
description: Spec 09 — Rune vs Luni parity matrix and pascal-anything differential gate registry.
alwaysApply: false
---

# Spec 09: Parity Matrix & `pascal-anything` Differential Gates

## Status Legend

| Code | Meaning |
|:---:|:---|
| **OK** | Ported to pure Free Pascal, covered by unit tests, and passing `pascal-anything gate` (`GATE PASS`) |
| **PART** | Core implemented, compiling cleanly, and verified; platform-specific host or deep backend expansions optional |
| **SPEC** | Architecture mapped; awaiting dedicated backend |
| **N/A** | Rust-ecosystem specific (e.g., `linkme` `rune-register` linker sections) |

## Active `pascal-anything` Differential Bridges (54 Bridges / 900 Cases)

| Upstream Source (`rune/...`) | Bridge (`pascal/...`) | Integrated Unit (`src/...`) | End-State | Gate | Enabled |
|---|---|---|---|---|---|
| `crates/rune-motion/src/easing.rs` | `pascal/luni_motion_easing_pas` | `src/motion/luni_motion_easing.pas` | `replace` | **PASS (100/100)** | `true` |
| `crates/rune-motion/src/spring.rs` | `pascal/luni_motion_spring_pas` | `src/motion/luni_motion_spring.pas` | `replace` | **PASS (36/36)** | `true` |
| `crates/rune-core/src/color.rs` | `pascal/luni_core_color_pas` | `src/core/luni_core_color.pas` | `replace` | **PASS (16/16)** | `true` |
| `crates/rune-core/src/blend_mode.rs` | `pascal/luni_core_blend_mode_pas` | `src/core/luni_core_blend_mode.pas` | `replace` | **PASS (182/182)** | `true` |
| `crates/rune-core/src/color_matrix.rs` | `pascal/luni_core_color_matrix_pas` | `src/core/luni_core_color_matrix.pas` | `replace` | **PASS (30/30)** | `true` |
| `crates/rune-core/src/machine.rs` | `pascal/luni_core_machine_pas` | `src/core/luni_core_machine.pas` (`Seq`, `Effects`) | `replace` | **PASS (15/15)** | `true` |
| `crates/rune-core/src/diagnostic.rs` | `pascal/luni_core_diagnostic_pas` | `src/core/luni_core_diagnostic.pas` (`OnDiagnostic`, `TapDiagnostics`, `EmitDiagnostic`, GPU emit) | `replace` | **PASS (18/18)** | `true` |
| `crates/rune-core/src/prefs.rs` | `pascal/luni_core_prefs_pas` | `src/core/luni_core_prefs.pas` (`sanitize`, store key, `config_dir`) | `replace` | **PASS (14/14)** | `true` |
| `crates/rune-core/src/dirs.rs` | `pascal/luni_core_dirs_pas` | `src/core/luni_core_dirs.pas` (XDG + `RUNE_DIRS_ROOT`) | `replace` | **PASS (7/7)** | `true` |
| `crates/rune-core/src/cold.rs` | `pascal/luni_core_cold_pas` | `src/core/luni_core_cold.pas` (`TColdInt`, `TSharedInt` COW) | `replace` | **PASS (9/9)** | `true` |
| `crates/rune-core/src/time/page_clock.rs` | `pascal/luni_core_time_page_clock_pas` | `src/core/luni_core_time.pas` (`Monotonic`, `PageInstant`) | `replace` | **PASS (2/2)** | `true` |
| `crates/rune-core/src/tok.rs` | `pascal/luni_core_tok_pas` | `src/core/luni_core_tok.pas` | `replace` | **PASS (8/8)** | `true` |
| `crates/rune-core/src/tracked.rs` | `pascal/luni_core_tracked_pas` | `src/core/luni_core_tracked.pas` | `replace` | **PASS (2/2)** | `true` |
| `crates/rune-core/src/time/local.rs` | `pascal/luni_core_time_local_pas` | `src/core/luni_core_time_local.pas` | `replace` | **PASS (5/5)** | `true` |
| `crates/rune-core/src/tracked/slab.rs` | `pascal/luni_core_tracked_slab_pas` | `src/core/luni_core_tracked.pas` (`PackCellKey`…) | `replace` | **PASS (5/5)** | `true` |
| `crates/rune-core/src/prefs/store.rs` + file IO | `pascal/luni_core_prefs_store_pas` | `src/core/luni_core_prefs.pas` (`.bad`, `WritePrefsAtomic`) | `replace` | **PASS (3/3)** | `true` |
| `crates/rune-core/src/shape/path.rs` | `pascal/luni_core_shape_path_pas` | `src/core/luni_core_shape.pas` (`PathPolygon`, `PathRotated`) | `replace` | **PASS (5/5)** | `true` |
| `crates/rune-core/src/shape/area.rs` | `pascal/luni_core_shape_area_pas` | `src/core/luni_core_shape.pas` (`ShapeAreaNew`, `ShapeAreaContains`) | `replace` | **PASS (6/6)** | `true` |
| `crates/rune-core/src/shape/stroke.rs` | `pascal/luni_core_shape_stroke_pas` | `src/core/luni_stroke_expand.pas` (closed solid, `DashPolyline`, miter clip) | `replace` | **PASS (15/15)** | `true` |
| `crates/rune-core/src/env.rs` | `pascal/luni_core_env_pas` | `src/core/luni_core_env.pas` (`EnvVar`, `EnvFlag`) | `replace` | **PASS (8/8)** | `true` |
| `crates/rune-core/src/growth.rs` (`substeps`, capped `GrowTrack`, paced `step_by`) | `pascal/luni_core_growth_pas` | `src/core/luni_core_growth.pas` + `luni_core_growth_pace.pas` | `replace` | **PASS (13/13)** | `true` |
| `crates/rune-core/src/growth/pace.rs` (`Pace::Climbing`, `climb`) | `pascal/luni_core_growth_pace_pas` | `src/core/luni_core_growth_pace.pas` | `replace` | **PASS (8/8)** | `true` |
| `crates/rune-core/src/growth/walk.rs` (capped alphabet, depth 3) | `pascal/luni_core_growth_walk_pas` | `src/core/luni_core_growth_walk.pas` + `walk_dev` in bridge | `replace` | **PASS (2/2)** | `true` |
| `crates/rune-core/src/theme.rs` | `pascal/luni_core_theme_pas` | `src/core/luni_core_theme.pas` (`ThemeFromJson`, `srgb_equivalent`, blend mode) | `replace` | **PASS (7/7)** | `true` |
| `crates/rune-core/src/task.rs` (`Tidy` idle schedule) | `pascal/luni_core_task_pas` | `src/core/luni_core_task.pas` | `replace` | **PASS (10/10)** | `true` |
| `crates/rune-core/src/marks.rs` | `pascal/luni_core_marks_pas` | `src/core/luni_core_marks.pas` (launch marks, `test_scope`, metrics) | `replace` | **PASS (9/9)** | `true` |
| `crates/rune-core/src/latest.rs` (native `Slot` land/start) | `pascal/luni_core_latest_pas` | `src/core/luni_core_latest.pas` | `replace` | **PASS (4/4)** | `true` |
| `crates/rune-taffy/src/lib.rs` | `pascal/luni_taffy_pas` | `src/taffy/luni_taffy.pas` | `replace` | **PASS (3/3)** | `true` |
| `crates/rune-image/src/place.rs` | `pascal/luni_image_place_pas` | `src/image/luni_image_place.pas` | `replace` | **PASS (11/11)** | `true` |
| `crates/rune-image/src/shelf.rs` | `pascal/luni_image_shelf_pas` | `src/image/luni_image_shelf.pas` | `replace` | **PASS (3/3)** | `true` |
| `crates/rune-text/src/measure.rs` | `pascal/luni_text_layout_pas` | `src/text/luni_text_layout.pas` | `replace` | **PASS (3/3)** | `true` |
| `crates/rune-staging/src/buffer.rs` | `pascal/luni_staging_buffer_pas` | `src/gpu/luni_staging.pas` | `replace` | **PASS (9/9)** | `true` |
| `crates/rune-edit/src/history.rs` | `pascal/luni_edit_pas` | `src/edit/luni_edit.pas` | `replace` | **PASS (4/4)** | `true` |
| `crates/rune-motion/src/gesture.rs` | `pascal/luni_motion_gesture_pas` | `src/motion/luni_motion_gesture.pas` | `replace` | **PASS (8/8)** | `true` |
| `crates/rune-core/src/shape/triangulate.rs` | `pascal/luni_core_shape_pas` | `src/core/luni_core_shape.pas` (+ SVG path case) | `replace` | **PASS (11/11)** | `true` |
| `crates/rune-text/src/direction.rs` | `pascal/luni_text_bidi_pas` | `src/text/luni_text_bidi.pas` | `replace` | **PASS (6/6)** | `true` |
| `crates/rune-core/src/live.rs` | `pascal/luni_core_live_pas` | `src/core/luni_core_live.pas` | `replace` | **PASS (6/6)** | `true` |
| `crates/rune-core/src/gradient.rs` | `pascal/luni_core_gradient_pas` | `src/core/luni_core_gradient.pas` | `replace` | **PASS (8/8)** | `true` |
| `crates/rune-motion/src/keyframes.rs` | `pascal/luni_motion_keyframes_pas` | `src/motion/luni_motion_keyframes.pas` | `replace` | **PASS (7/7)** | `true` |
| `crates/rune-i18n/src/format.rs` | `pascal/luni_i18n_pas` | `src/i18n/luni_i18n.pas` | `replace` | **PASS (12/12)** | `true` |
| `crates/rune-motion/src/looping.rs` | `pascal/luni_motion_loop_pas` | `src/motion/luni_motion_loop.pas` | `replace` | **PASS (9/9)** | `true` |
| `crates/rune/src/window/pointer_dispatch.rs` + `keyboard_dispatch.rs` (parse/resolve + polled keys) | `pascal/luni_input_dispatch_pas` | `src/runtime/luni_input_dispatch.pas` + runtime queue | `replace` | **PASS (31/31)** | `true` |
| `crates/rune-kit/src/controls/time_field/value.rs` | `pascal/luni_kit_calendar_pas` | `src/kit/luni_kit.pas` (calendar helpers) | `replace` | **PASS (10/10)** | `true` |
| `crates/rune-kit/src/controls/color_picker/hsv.rs` | `pascal/luni_kit_hsv_pas` | `src/kit/luni_kit.pas` | `replace` | **PASS (10/10)** | `true` |
| `crates/rune-kit/src/diff/myers.rs` | `pascal/luni_kit_myers_pas` | `src/kit/luni_kit.pas` | `replace` | **PASS (8/8)** | `true` |
| `crates/rune/src/runtime/input/touch.rs` (hold timers + `step_hold` subset) | `pascal/luni_touch_hold_pas` | `src/runtime/luni_touch_hold.pas` + `Touch()` hold | `replace` | **PASS (26/26)** | `true` |
| `crates/rune/src/runtime/input/touch_machine.rs` + `edge_drag.rs` (pure) | `pascal/luni_touch_machine_pas` | `src/runtime/luni_touch_machine.pas`, `luni_edge_drag.pas` | `replace` | **PASS (137/137)** | `true` |
| `crates/rune/src/runtime/input/pointer/claim.rs` (`touch_drag_claim`) | `pascal/luni_touch_claim_pas` | `src/runtime/luni_touch_claim.pas`, `luni_runtime.pas` (`ResolveTouchDragClaim`) | `replace` | **PASS (7/7)** | `true` |
| `crates/rune/src/el/virtual_list/places.rs` (+ `anchor_delta` scroll) | `pascal/luni_virtual_places_pas` | `src/runtime/luni_virtual_places.pas`, `luni_virtual_anchor.pas` | `replace` | **PASS (23/23)** | `true` |
| `crates/rune/src/el/virtual_list.rs` (overscan window subset) | `pascal/luni_virtual_window_pas` | `src/runtime/luni_virtual_window.pas`, `FlattenNode` virtual expand | `replace` | **PASS (15/15)** | `true` |
| `crates/rune/src/el/virtual_list/append.rs` (`try_append_rows`, mismatch probes) | `pascal/luni_virtual_append_pas` | `src/runtime/luni_virtual_append.pas`, snap `Keys` + `AppendOnlyFast` | `replace` | **PASS (11/11)** | `true` |
| `crates/rune/src/runtime/input/autoscroll.rs` (pure step + speed + pan cursor; press ending autoscroll still fires `on_any_press`) | `pascal/luni_autoscroll_pas` | `src/runtime/luni_autoscroll.pas` + `MiddleAutoscroll*` in runtime | `replace` | **PASS (13/13)** | `true` |
| `crates/rune/src/clipboard/tx.rs` (Tx copy merge) | `pascal/luni_clipboard_tx_pas` | `luni_tx.pas` + `luni_clipboard.pas` | `replace` | **PASS (7/7)** | `true` |
| `crates/rune/src/runtime/input/titlebar.rs` (`TitlebarPress` pair/Region/Move) | `pascal/luni_titlebar_press_pas` | `luni_titlebar_press.pas` + runtime titlebar wiring | `replace` | **PASS (15/15)** | `true` |

## Coverage Summary (Rune vs Luni, 2026-12-03)

| Metric | Rune (`anomalyco/rune`) | Luni (this repository) |
|---:|---|---|
| Workspace crates | 26 | 1 unified `src/` framework (`FCL`-only) |
| Pascal files in `src/` | — | **61** units/programs (~**26k** LOC) + `luni_gpu_vk_spv.inc` |
| Lazarus packages | — | `luni.lpk` (FCL) + `packages/luni_components` + `packages/luni_design` (Spec 11); `packages/luni_lcl` legado |
| `pascal-anything` `GATE PASS` bridges | — | **54** (all enabled; `pascal-anything log .`) |
| Replay cases in `cases.jsonl` | ~10k+ `#[test]` em crates | **900** differential cases (**54 gates**) |
| End-to-end test suite | upstream Cargo tests | `tests/test_luni.lpr` (**118** grupos `[PASS]`) |
| Upstream escala | ~3357 `.rs`, ~1.07M LOC | Paridade **comprovada** só nas fatias bridgadas + E2E headless |

## Crate-by-Crate Parity Matrix (All 26 Upstream Crates)

| Upstream Crate | Luni Subsystem | Status | Notes / Optional Platform Extensions |
|---|---|---|---|
| `rune-motion` | `src/motion/` | **PART** | `TSpring`, `TLayer`, `Easing`, `Gesture`, `TAnimationStore`, `TKeyframeTrack` (`Linear`, `Cubic`, `Spring`, `Move`) + `StaggerDelay`, `TLuniLoopTrack` (`lkOpacity`, `lkScale`, `lkRotation`, `lkSlide`). |
| `rune-core` | `src/core/` | **PART** | `Color`, `Gradient`, **`BlendMode`**, **`ColorMatrix`**, **`Diagnostic`** (truncate + bounded dedup), `Tok`, **`Machine`** (`Seq`/`Effects` gated), `Shape` (SVG 2 + ear-clipping + Eberly hole bridging), `Live` (`TLiveFloat`/`TGrowTrack`), **`Growth`** (`GrowTrack` + runtime growth stack + streaming feather clip), **`Marks`** (launch marks wired on `Frame`), `Dirs`/`Prefs` (XDG + JSON), `Tracked`/`Latest`. |
| `rune-taffy` | `src/taffy/` | **PART** | Flexbox (`Row`/`Col`, `WrapFlex`, alignment, `Gap`, `Padding`/`Px`/`Py`, `Margin`, `FlexGrow`, `FlexShrink`, `Absolute`, `MeasureFunc`), `EqualColumns`, `GridCols` (`px` + `fr`), and 9-slot `MeasureCache`. |
| `rune-image` | `src/image/` | **PART** | `ImageRect`, `ScaledDimensions`, `DownsampleRgbaLinear`, `TShelves`, `TLuniImageAtlas`, PNG/JPEG/BMP codecs + PNG export. |
| `rune-text` | `src/text/` | **PART** | `MeasureTextLines`, `luni_text_bidi`, Fontconfig + FreeType glyph atlas + live dynamic **HarfBuzz** shaping, `LayoutRichSpans`, `CaretOffsetAtX`, 8x8 fallback. |
| `rune-ref` | `src/render/luni_ref.pas` | **PART** | All primitives + offscreen `lkLayer`/`lkLayerEnd` group opacity/rotation + `RasterizeBackdropBlur` linear blur & SDF -> PNG/PPM. |
| `rune` (`el`, `runtime`, `tooling`, `a11y`, `clipboard`) | `src/runtime/`, `luni_a11y.pas`, `luni_clipboard.pas`, `luni_tooling.pas`, `luni.pas` | **PART** | `TEl` + `TLuniCx`, `FActionQueue` (pointer + keyboard + secondary), `SetWindowOnKey`, batched/immediate dispatch, `Touch()` tap + long-press (`DirectTimer` / `ConfirmingTimer`), `SetTouchLongPress` / `SetTouchHoldPolicy`, `luni_touch_machine` slop, `.Matched`/`.Modal`, handlers principais. Ver **Spec 10** para `step_touch` / pan-fling. |
| `rune-staging` / `rune-gpu` | `src/gpu/` | **PART** | `PaddedRowBytes`, `NextCapPow2`, `TLuniGlUberRenderer` (OpenGL 3.3 Core + offscreen FBO `lkLayer` compositing + `lkBackdropBlur`), `TVkUberContext` (Vulkan logical device, queue, command pool, precompiled SPIR-V shader modules `luni_gpu_vk_spv.inc`, pipeline layout, host-visible 128-byte instance upload buffer). Optional: full Vulkan WSI swapchain presentation loop. |
| `rune` (`window`, `platform`) | `src/platform/`, `luni.lpk`, `packages/luni_lcl/` | **PART** | Zero-LCL X11/GLX host (`XdndDrop`/XIM UTF-8/wheel/clipboard), `luni_window_wayland` (`libwayland-client.so.0` / `libwayland-egl.so.1` probe & host), `luni_platform_host` dispatcher + `MenuNew`/`TrayNew`, `PickOpenFile`/`PickSaveFile`, `luni.lpk` (`FCL`-only) + optional `luni_lcl.lpk`. Optional: Win32/Cocoa/Web native event pumps. |
| `rune-edit` | `src/edit/luni_edit.pas` | **PART** | UTF-8 `TLuniTextEdit`, selection, `Ctrl+A/C/X/V/Z`, 128-step undo/redo, password masking, IME preedit, multi-caret. |
| `rune-kit` | `src/kit/luni_kit.pas` | **PART** | All 26 `Kit*` builders + `examples/kit_gallery` explorer (7 sections, `virtual_rows` feed, knobs/toast/dialog; `--scene` / `--list-scenes` / `--snap` / `--size`). **Gate A (live):** `scripts/luni-kit-gallery-gate.sh` — Luni GLX vs **live** Rune kit-gallery (`perf/kit-gallery-parity/scenes.json`, 15 stories). **Gate B (demo goldens):** `scripts/luni-rune-demo-parity.py` — Luni GLX vs PNGs in `../rune/demo/` (115 files; **18** mapped today). `demo/kit/side-*.png` middle column ≈ Rune @2x reference (`scripts/text-goldens.py`). Not full visual parity with all `demo/` stills until stories + examples are ported. |
| `rune-fx` / `rune-light` | `src/fx/luni_fx.pas` | **PART** | Procedural CPU FX & 2.5D lighting buffers (`fxGlow`, `fxPulse`, `fxAurora`, `fxElectric`, `fxChecker`, `fxLinearWash`, `fxLight25D`) -> `TLuniPixels`. |
| `rune-highlights` | `src/highlights/luni_highlights.pas` | **PART** | AOT tokenizer (`Pascal`, `Rust`, `TypeScript`, `Json`, `Markdown`, `Plain`) + theme colors (`KitCodeView`). |
| `rune-mermaid` | `src/mermaid/luni_mermaid.pas` | **PART** | `flowchart TD/LR` and `sequenceDiagram` parser + layered layout + `TShape` renderer (`KitMermaidView`). |
| `rune-i18n` | `src/i18n/luni_i18n.pas` | **PART** | `Ti18nCatalog`, BCP-47 fallback, `{var}` templates, CLDR plurals, numbers, lists (`12/12 GATE PASS`). |
| `rune-notify` | `src/notify/luni_notify.pas` | **PART** | `notify-send` desktop alerts + in-app `TLuniNotifyQueue` with `TLiveFloat` fade-out. |
| `rune-spell` | `src/spell/luni_spell.pas` | **PART** | Dynamic `libhunspell-1.7.so.0` + `/usr/share/hunspell` + fallback dict. |
| `rune-knobs` | `src/knobs/luni_knobs.pas` | **PART** | `TKnobRegistry` float/bool tuning + JSON export/import + `KitKnobsPanel`. |
| `rune-media` | `src/media/luni_media.pas` | **PART** | Dynamic PipeWire / PulseAudio probe + PCM sine generator. |
| `procwatch` / `rune-perf` | `src/perf/luni_perf.pas` | **PART** | `/proc/self/statm` RSS, `/proc/self/fd` count, ring-buffered frame stats, stall detection, JSON snapshot. |
| `rune-cli` | `src/cli/luni_cli.lpr` | **PART** | `new` (`.lpr` + `build.sh` + `.lpi`), `build`, `check`, `doctor`, `version`, `help`. |
| `rune-mac` / `rune-register` / `rune-psychoscript` | `src/platform/` | **SPEC / N/A** | macOS Cocoa (`rune-mac`), Rust `linkme` linker macros (`rune-register` -> **N/A**), JS sandbox (`rune-psychoscript`). |
