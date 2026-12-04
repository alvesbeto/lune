# Luni

**English** · [Português (Brasil)](README.pt-BR.md)

A native Free Pascal UI framework completely based on and ported from [`anomalyco/rune`](https://github.com/anomalyco/rune) using [`pascal-anything`](https://github.com/alvesbeto/pascal-anything).

Because **Luni is a new graphical UI framework itself**, it does **not** use Lazarus LCL UI components (`Forms`, `Controls`, `StdCtrls`, `.lfm`) inside its core. It compiles directly with pure Free Pascal (`fpc`, `{$mode objfpc}{$H+}`) via `luni.lpk` (`FCL`-only) and also ships an optional `packages/luni_lcl/luni_lcl.lpk` host adapter for existing Lazarus LCL applications.

## Implemented Capabilities (49 Units/Programs / 18,004 LOC)

- **Core, Motion & Reactive State (`src/core/`, `src/motion/`)**: Linear sRGB/OKLCH/OKLab/P3 color + multi-stop CSS linear gradients (`luni_core_gradient`), tokens (`luni_core_tok`), fencing `Seq`/`Attempt`, SVG 2 parser + ear-clipping triangulation + Eberly polygon hole stitching (`TriangulatePolygonWithHoles`), XDG/rooted `AppDirs` + JSON `TPrefsStore` (`luni_core_prefs`), `TTrackedCell`/region dependency tracking + `TLatestStamp` (`luni_core_tracked`), `TLiveFloat` + `TGrowTrack` (`luni_core_live`), SwiftUI `TSpring`, closed-form `TLayer`, WebKit `TCubicBezier`, `TKeyframeTrack` + `StaggerDelay`, `TLuniLoopTrack` periodic/finite phase loops (`luni_motion_loop`), gestures (`GestureProject`, `RubberBand`), and `TAnimationStore`.
- **Layout, Text, BiDi, Highlights & Spell Check (`src/taffy/`, `src/text/`, `src/highlights/`, `src/spell/`)**: `TLuniLayoutStore` with 9-slot measure caching (`Row`, `Column`, `WrapFlex`, `EqualColumns` & `px`/`fr` CSS `GridCols`, alignment, `Absolute`, `MeasureFunc`), BiDi first-strong direction & isolates (`luni_text_bidi`), Fontconfig + FreeType glyph atlas + live dynamic **HarfBuzz** (`hb_shape`/`hb_ft_font_create`) shaping + `LayoutRichSpans` + `CaretOffsetAtX`, AOT syntax highlighter (Pascal, Rust, TypeScript/JS, JSON, Markdown), and dynamic `libhunspell-1.7.so.0` spell checking.
- **Image, Procedural FX, Mermaid & Media (`src/image/`, `src/fx/`, `src/mermaid/`, `src/media/`)**: `ImageRect`, linear mipmaps, shelf atlas, PNG/JPEG/BMP codecs, procedural FX surfaces (`fxGlow`, `fxPulse`, `fxAurora`, `fxElectric`, `fxLight25D`), Mermaid `flowchart`/`sequenceDiagram` parser + `TShape` renderer, and PipeWire/PulseAudio capability probe + PCM synthesis.
- **Rendering, GPU, Windowing, Dialogs & Clipboard (`src/render/`, `src/gpu/`, `src/platform/`)**: 128-byte `TLuniInstance` ABI (`lkRect`..`lkBackdropBlur`), OpenGL 3.3 Core (`TLuniGlUberRenderer` with offscreen FBO `lkLayer`/`lkLayerEnd` rotation & opacity compositing + `lkBackdropBlur`) + CPU `luni_ref` renderers, Vulkan `TVkUberContext` (`libvulkan.so.1` physical/logical device, queue, command pool, precompiled SPIR-V vertex/fragment shader modules `luni_gpu_vk_spv.inc`, pipeline layout, host-visible 128-byte instance upload buffer), X11/GLX + Wayland (`libwayland-client.so.0` / `libwayland-egl.so.1`) host dispatch (`luni_platform_host`), native menu/tray specs (`MenuNew`, `TrayNew`), `PickOpenFile`/`PickSaveFile` (`luni_platform_dialogs`), and `MemoryClipboard` + X11 `CLIPBOARD`/`PRIMARY`/`XdndDrop`.
- **Runtime, Accessibility, Editing, i18n, Notify, Perf, Knobs, Kit & CLI (`src/runtime/`, `src/edit/`, `src/i18n/`, `src/notify/`, `src/perf/`, `src/knobs/`, `src/kit/`, `src/cli/`)**: `TLuniRuntime`, `TLuniCx`, `.Matched(Key)`, `.Modal`/`.OnEscape`, `.LayerAlpha`/`.Rotate`, `.BackdropBlur`, `.OnFileDrop`, `.LiveOpacity`/`.LiveOffsetX/Y`, AccessKit/AT-SPI2 semantic tree (`luni_a11y`, `--a11y` JSON export, `libatspi.so.0`/`libdbus-1.so.3` probe), `TLuniTextEdit` (masked password, IME preedit, multi-caret), `Ti18nCatalog` (CLDR plurals, numbers, lists), desktop/in-app notifications, `/proc/self/statm` perf telemetry, `TKnobRegistry`, 26 `luni_kit` components showcased in `examples/kit_gallery`, and `bin/luni` (`new`, `build`, `check`, `doctor`, `version`).
- **SDD & Differential Verification (`.agents/rules/`, `pascal/`)**: Verified by **17 `GATE PASS` `pascal-anything` bridges (245 cases)** and **21** end-to-end test groups in `tests/test_luni.lpr`.

## Build & Run

```bash
./build.sh
./bin/test_luni
./bin/luni doctor
./bin/hello --tree
./bin/kit_gallery --list-scenes
./bin/kit_gallery --a11y
./bin/kit_gallery --scene ui-switch--basic --size 720x300 --snap switch.ppm --dark --frames 1 --scale 1
# default --snap uses OpenGL (GLX pbuffer); cpu ref only with --snap-cpu
./bin/kit_gallery --scene explorer --snap explorer.ppm --dark
# Rune reference (GPU-less Linux: WGPU_BACKEND=gl + Lavapipe ICD)
cargo build -p kit-gallery --release --manifest-path ../rune/Cargo.toml
WGPU_BACKEND=gl ../rune/target/release/kit-gallery --scene ui-switch--basic --theme dark --size 720x300 --snap rune.png
python3 scripts/luni-kit-gallery-compare.py   # RGB diffs -> perf/kit-gallery-parity/
./scripts/luni-kit-gallery-gate.sh            # fail on regression vs baseline.json + Rune snaps
pascal-anything log .
```
