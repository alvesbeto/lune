# Changelog

All notable changes and parity milestones for **Luni** (Free Pascal UI framework ported from [`anomalyco/rune`](https://github.com/anomalyco/rune) using [`pascal-anything`](https://github.com/alvesbeto/pascal-anything)) are documented in this file.

## [Unreleased]

### Added
- **Luni as LCL alternative (ADR-0006, Spec 11)**: `.lunefm` forms, `packages/luni_components` (`TLuniForm`, `TLuniPanel`, `TLuniButton`), `packages/luni_design` palette registration, `installer/detect_lazarus.sh`, Luni Application project template, `docs/lcl-luni-property-parity.md`, SDD sync checklist in `workflow.md`.
- **Spec 11 P1**: `luni_form_runtime.RunLuniForm` bridges TLuni* → `TEl` + `LuniRun`; template `project1.lpr` uses native loop; design-time verb *Snap position to 8px grid*.
- **Spec 11 P2**: `.lunefm` I/O (`luni_fm_stream`), design canvas (drag/resize), `TLuniLabel`/`TLuniEdit`, Lazarus wizard *Luni Application*, `installer/luni-setup` (+ `luni-setup.ps1` stub), template loads `unit1.lunefm`.
- **Lazarus packages**: `lunilib.lpk` + `lunilib.pas` driver (avoid root `luni.pas` stub); `scripts/lazarus-build-packages.sh`; component unit `luni_edit_control` (no clash with `src/edit/luni_edit`).

## [0.5.0] - 2026-12-03

### Added
- **Offscreen GL FBO Layer Compositing & Backdrop Blur (`src/gpu/luni_gpu_gl.pas`, `src/render/luni_render_types.pas`, `src/render/luni_ref.pas`, `src/runtime/luni_el.pas`, `src/runtime/luni_runtime.pas`)**:
  - Implemented recursive `lkLayer`..`lkLayerEnd` offscreen framebuffer (`glGenFramebuffers`/`glBindFramebuffer`/`glFramebufferTexture2D`) compositing with rotation (`u_angle`) and group opacity (`u_opacity`) in `TLuniGlUberRenderer`.
  - Added `.BackdropBlur(Sigma, Tint)` (`lkBackdropBlur = 13`, `MakeBackdropBlurInstance`) across `TEl`, `TLuniRuntime`, `luni_ref` (`RasterizeBackdropBlur` linear box blur + rounded SDF), and GLSL 330 (`kind > 12.5` translucent glass shader path).
- **Vulkan Device, SPIR-V Shader Modules & Instance Buffer (`src/gpu/luni_gpu_vk.pas`, `src/gpu/luni_gpu_vk_spv.inc`)**:
  - Precompiled GLSL 450 vertex (`640` words) & fragment (`132` words) shaders via `glslc` into `VK_UBER_VERT_SPV` and `VK_UBER_FRAG_SPV`.
  - Added `TVkUberContext` (`InitVulkan`, `UploadInstances`, `Destroy`) creating logical `VkDevice`, graphics `VkQueue`, `VkCommandPool`, vertex/fragment `VkShaderModule`s, `VkPipelineLayout`, and host-visible coherent `VkBuffer`/`VkDeviceMemory` holding 128-byte `TLuniInstance` streams.
- **Accessibility Tree (`src/runtime/luni_a11y.pas`), Wayland Host (`src/platform/luni_window_wayland.pas`), Menus & Platform Dispatcher (`src/platform/luni_platform_host.pas`)**:
  - Added AccessKit/AT-SPI2 semantic tree builder (`BuildA11yTree`, `ExportA11yTreeJson`, `TriggerA11yPress`, `ProbeA11yPlatform` for `libatspi.so.0` / `libdbus-1.so.3`) and `--a11y` inspection flag in `luni_tooling.pas`.
  - Added dynamic `libwayland-client.so.0` / `libwayland-egl.so.1` probe & host (`ProbeWaylandHost`, `RunWaylandWindow`), cross-platform backend dispatcher (`DetectPlatformBackend`, `RunPlatformWindow`), and structured menu/tray specs (`MenuNew`, `MenuAddItem`, `MenuAddSeparator`, `MenuTriggerById`, `TrayNew`).
- **Verification & Tooling (`luni.pas`, `luni.lpk`, `luni_cli.lpr`, `tests/test_luni.lpr`)**:
  - Updated `luni doctor` to probe `libwayland-client.so.0` and `libatspi.so.0`.
  - Expanded `tests/test_luni.lpr` to **21** passing end-to-end test groups across **49** Pascal source files (**18,004** LOC in `src/`, plus `luni_gpu_vk_spv.inc`).

## [0.4.0] - 2026-12-03

### Added
- **Looping Phase Tracks (`src/motion/luni_motion_loop.pas`, bridge `pascal/luni_motion_loop_pas`)**:
  - Ported from `crates/rune-motion/src/looping.rs`: `TLoopKind` (`lkOpacity`, `lkScale`, `lkRotation`, `lkSlide`), `TLuniLoopTrack`, `LoopTrackNew`, `LoopTrackSampleScalar`, `LoopTrackSampleSlide`, `LoopTrackActive`, `LoopTrackAdvance`, and `LoopTrackFinish` (`GATE PASS (6/6 checks), 9/9 cases match`, enabled). Total across repo: **17** `GATE PASS` bridges / **245** cases.
- **Eberly Polygon Hole Triangulation (`src/core/luni_core_shape.pas`)**:
  - Added David Eberly mutually-visible bridge stitching (`TriangulatePolygonWithHoles` and `ShapeAddFillWithHoles`) plus coordinate-coincidence ear checks for complex perforated SVGs/polygons.
- **Offscreen Layer Composites (`lkLayer` / `lkLayerEnd`) & Runtime Rotation**:
  - `src/render/luni_render_types.pas`, `src/render/luni_ref.pas`, `src/runtime/luni_el.pas`, `src/runtime/luni_runtime.pas`: added `.LayerAlpha(A)` and `.Rotate(AngleRad)` emitting `lkLayer` / `lkLayerEnd` markers, rasterized with true offscreen framebuffers and bilinear 2D rotation blending in `luni_ref`.
- **CSS Grid Track Templates (`px` + `fr`), Measure Cache, Rich Text Spans & Multi-Caret/Masked Edit**:
  - `src/taffy/luni_taffy.pas`: added `GridTemplateCols` (`GridCols` with positive `px` and negative `fr` fractions) and 9-slot `MeasureSubtree` caching.
  - `src/text/luni_text.pas`: added `TRichTextSpan`, `RichSpan`, and `LayoutRichSpans` for mixed-style/underline text runs.
  - `src/edit/luni_edit.pas` & `src/kit/luni_kit.pas`: added password masking (`Masked`, `MaskChar`, `DisplayText`), IME `Preedit`, and `ExtraCarets` multi-caret APIs.
- **Vulkan Device Enumeration, X11 XDND File Drops & Native File Pickers**:
  - `src/gpu/luni_gpu_vk.pas`: upgraded `ProbeVulkanCapability` to execute dynamic `vkCreateInstance` + `vkEnumeratePhysicalDevices` + `vkGetPhysicalDeviceProperties`, reporting hardware adapter name and type (`Intel(R) UHD Graphics 770 (ADL-S GT1) [integrated-gpu]`).
  - `src/platform/luni_platform_dialogs.pas` & `src/platform/luni_window_x11.pas`: added `ParseUriListPayload`, `PickOpenFile`/`PickSaveFile` (`zenity`/`kdialog`), full X11 `XdndEnter`/`XdndPosition`/`XdndStatus`/`XdndDrop`/`XdndSelection`/`XdndFinished` negotiation, and `.OnFileDrop(...)` on `TEl`/`TLuniRuntime`.
- **Showcase & Tests**:
  - `examples/kit_gallery/kit_gallery.lpr`: added 3rd `Viz` tab showcasing `KitCodeView`, `KitBarChart`, and `KitMermaidView`.
  - `tests/test_luni.lpr`: expanded to **19** passing end-to-end test groups across **46** Pascal files / **16,626** LOC in `src/`.

## [0.3.0] - 2026-12-03

### Added
- Three differential bridges (`luni_core_gradient_pas`, `luni_motion_keyframes_pas`, `luni_i18n_pas`), live HarfBuzz shaping, `luni_highlights`, `luni_spell` (`libhunspell-1.7.so.0`), `luni_fx`, `luni_mermaid`, `luni_notify`, `luni_perf`, `luni_media`, `luni_knobs`, `luni_core_prefs`, `luni_core_tracked`, 10 rich `luni_kit` widgets, and `luni build`/`check` CLI commands.

## [0.2.0] - 2026-12-03

### Added
- `luni_text_bidi_pas` (`6/6`), `luni_core_live_pas` (`6/6`), `FlexWrap`, `EqualColumns`, `.Matched`, `.Modal`/`.OnEscape`, `TLuniCx`, `KitSegmented`, `KitAccordion`, `KitDialog`, `KitToast`.

## [0.1.5] - 2026-12-03

### Added
- `luni_core_shape_pas` (`8/8`), 10 uber-shader/CPU primitives, X11 clipboard + XIM input, `luni.lpk` (`FCL`-only) + optional `packages/luni_lcl/luni_lcl.lpk`.

## [0.1.0] - 2026-12-03

### Added
- Initial vertical slice: 10 initial `pascal-anything` bridges, `TLuniRuntime`, OpenGL 3.3 Core renderer, `luni_ref`, FreeType + Fontconfig glyph atlas, and PNG/JPEG/BMP image pipeline.
