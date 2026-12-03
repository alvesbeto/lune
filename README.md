# Luni

**English** · [Português (Brasil)](README.pt-BR.md)

A native Free Pascal UI framework completely based on and ported from [`anomalyco/rune`](https://github.com/anomalyco/rune) using [`pascal-anything`](https://github.com/alvesbeto/pascal-anything).

Because **Luni is a new graphical UI framework itself**, it does **not** use Lazarus LCL UI components (`Forms`, `Controls`, `StdCtrls`, `.lfm`). It compiles directly with pure Free Pascal (`fpc`, `{$mode objfpc}{$H+}`).

## Features Implemented in the Initial Vertical Slice

- **Analytic Motion (`src/motion/`)**: SwiftUI-style `TSpring` (`duration`, `bounce`), closed-form underdamped/critically-damped/overdamped/decay/tween/Hermite `TLayer` solver, WebKit-exact `TCubicBezier` easing, `luni_motion_gesture` (`GestureProject`, `RubberBand`, `VelocityTracker`), and `TAnimationStore` with velocity-preserving retargeting.
- **Core Primitives (`src/core/`)**: Linear sRGB `TColorLuni`, `Oklch`/`Oklcha`, Display P3, `#rgb/#rrggbb/#rrggbbaa` hex parsing, OKLab premultiplied color interpolation, design tokens (`luni_core_tok`), and fencing `TLuniSeq`/`TLuniAttempt` state machines (`luni_core_machine`).
- **Retained Layout (`src/taffy/`)**: `TLuniLayoutStore` and `TCompactStyle` supporting Flexbox (`Row`, `Column`, `Center`, `Gap`, `Padding`, `FlexGrow`, `Absolute` positioning, and leaf `MeasureFunc`).
- **Image Pipeline (`src/image/`)**: `ImageRect`, linear-light `DownsampleRgbaLinear`, vertical-band `TShelves` allocator, content-addressed `TLuniImageAtlas`, and PNG/JPEG/BMP codecs + PNG export via FCL.
- **Text Pipeline (`src/text/`)**: UTF-8 greedy line wrapping (`MeasureTextLines`), Fontconfig + FreeType (`freetypehdyn`) glyph rasterization into an R8 shelf atlas, with deterministic headless fallback.
- **128-byte Render ABI & CPU Reference Rasterizer (`src/render/`)**: Exact 128-byte `TLuniInstance` uber-quad record and `luni_ref` scalar CPU renderer with antialiased rounded-rect SDFs, borders, alpha blending, R8 FreeType glyphs, RGBA images, and `.png`/`.ppm` output.
- **GPU Staging & OpenGL 3.3 Uber-Quad Renderer (`src/gpu/`)**: `PaddedRowBytes`, `NextCapPow2`, and `TLuniGlUberRenderer` running instanced GLSL 330 core shaders over the 128-byte `TLuniInstance` stream (rounded rects, analytic Gaussian shadows, vertical gradients, R8 glyphs, RGBA8 images).
- **Native X11/GLX Window Host (`src/platform/`)**: Direct X11 + GLX windowing without Lazarus LCL (pointer move/hover, press/release, mouse wheel `Button4`/`Button5`, keyboard `XLookupString`, resize, close).
- **Text Editing, Components & CLI (`src/edit/`, `src/kit/`, `src/cli/`)**: `TLuniTextEdit` (UTF-8 caret/selection + 128-step undo/redo), `luni_kit` (`KitCard`, `KitBadge`, `KitButton`, `KitSwitch`, `KitCheckbox`, `KitSlider`, `KitTabItem`, `KitScrollArea`, `KitTextInput` in `examples/kit_gallery`), and `bin/luni` (`doctor`, `new <dir>`, `version`, `help`).
- **Declarative Tree & Retained Runtime (`src/runtime/`, `src/luni.pas`)**: `LuniEl`, `LuniCol`, `LuniRow`, `LuniText` builders, `TLuniRuntime` (`Measure -> Apply -> StepMotion -> Build`) with `ScrollY` retained scroll state and hierarchical viewport clipping, hit testing, spring-animated property reconciliation, and headless `--tree` / `--snap` tooling (`src/tooling/`).
- **Full SDD Documentation (`.agents/rules/`)**: Rules, 5 ADRs, and 10 subsystem specs (`00`–`09`) mapping all 26 upstream Rune crates, backed by 10 `GATE PASS` `pascal-anything` bridges.

## Build & Run

```bash
./build.sh
./bin/test_luni
./bin/luni doctor
./bin/hello --tree
./bin/kit_gallery --snap gallery.png --scene active
pascal-anything log .
```
