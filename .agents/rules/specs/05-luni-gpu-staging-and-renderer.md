---
description: Spec 05 — luni_staging, luni_gpu_gl (OpenGL 3.3 uber-quad + FBO layers), luni_gpu_vk (Vulkan SPIR-V + device/buffer), TLuniInstance (128B), and CPU scalar renderer luni_ref.
alwaysApply: false
---

# Spec 05: `luni_gpu`, `luni_staging`, `luni_render` and `luni_ref`

## Scope and Origin in Rune

- `rune-staging`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-staging/src/`
- `rune-gpu`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-gpu/src/`
- `rune-ref`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-ref/src/`
- `rune/render` and `rune/shaders`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune/src/render/` and `shaders/shader.wgsl`

## Delivered Contracts and Capabilities (`src/render/`, `src/gpu/`)

1. **128-byte Instance ABI Contract (`src/render/luni_render_types.pas`)**:
   - `TLuniInstance` (`packed record` of 128 bytes = 8 x `vec4`), `TLuniGlobals` (32 bytes), and `TLuniKind` covering `lkRect`, `lkShadow`, `lkGlyph`, `lkInsetShadow`, `lkImage`, `lkGradient`, `lkRadialGrad`, `lkTri`, `lkLayer`, `lkLayerEnd`, and `lkBackdropBlur` (`MakeBackdropBlurInstance`, kind 13).
2. **Staging (`src/gpu/luni_staging.pas`)**:
   - Ported from `crates/rune-staging/src/buffer.rs`: `PaddedRowBytes` (256-byte row alignment), `NextCapPow2` (power-of-two capacity growth), and `UnpadRows`.
3. **OpenGL 3.3 Core Renderer (`src/gpu/luni_gpu_gl.pas`)**:
   - `TLuniGlUberRenderer` using official FPC `gl` + `glext` bindings (`Load_GL_VERSION_3_3`).
   - Instanced GLSL 330 core uber-shader (`UberVertexShaderSrc`, `UberFragmentShaderSrc`) with rounded-rect SDFs, borders, dashed borders, Gaussian shadows, inset shadows, gradients, R8 glyph atlas, RGBA8 image atlas, triangle splats, and `lkBackdropBlur` (`kind > 12.5`) translucent glass blend.
   - Recursive offscreen framebuffer (`glGenFramebuffers`/`glBindFramebuffer`/`glFramebufferTexture2D`) compositing for `lkLayer`..`lkLayerEnd` via `LayerCompositeVertexShaderSrc` / `LayerCompositeFragmentShaderSrc` (`u_layer_tex`, `u_pivot`, `u_angle`, `u_opacity`).
4. **Vulkan Shader/Device/Upload Pipeline (`src/gpu/luni_gpu_vk.pas`, `src/gpu/luni_gpu_vk_spv.inc`)**:
   - Dynamic `libvulkan.so.1` capability probe (`ProbeVulkanCapability`) enumerating physical GPU devices.
   - `TVkUberContext` (`InitVulkan`, `UploadInstances`, `Destroy`) creating `VkInstance`, graphics `VkQueue`, `VkCommandPool`, precompiled SPIR-V `VkShaderModule`s (`VK_UBER_VERT_SPV`: 640 words, `VK_UBER_FRAG_SPV`: 132 words), `VkPipelineLayout`, and host-visible coherent `VkBuffer` + `VkDeviceMemory` for 128-byte `TLuniInstance` uploads.
5. **CPU Scalar Reference Renderer (`src/render/luni_ref.pas`)**:
   - Pixel-accurate parity for all shader primitives, offscreen `lkLayer` rotation & opacity compositing, and `RasterizeBackdropBlur` linear box blur + rounded SDF tinting -> `.png`/`.ppm`.

## Associated `pascal-anything` Bridges

- `pascal/luni_staging_buffer_pas` (`crates/rune-staging/src/buffer.rs`) — `GATE PASS` (9/9), `enabled`
