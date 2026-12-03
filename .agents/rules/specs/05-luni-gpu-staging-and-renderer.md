---
description: Spec 05 — luni_staging, luni_gpu_gl (OpenGL 3.3 uber-quad), TLuniInstance (128B) e renderizador escalar CPU luni_ref.
alwaysApply: false
---

# Spec 05: `luni_gpu`, `luni_staging`, `luni_render` e `luni_ref`

## Escopo e Origem em Rune

- `rune-staging`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-staging/src/`
- `rune-gpu`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-gpu/src/`
- `rune-ref`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-ref/src/`
- `rune/render` e `rune/shaders`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune/src/render/` e `shaders/shader.wgsl`

## Capacidades e Contratos Entregues (`src/render/`, `src/gpu/`)

1. **Contrato ABI de 128 bytes (`luni_render_types.pas`)**:
   - `TLuniInstance` (`packed record` de 128 bytes = 8 × `vec4`), `TLuniGlobals` (32 bytes), `TLuniKind` (`lkRect`, `lkShadow`, `lkGlyph`, ..., `lkImage`, ..., `lkBackdropBlur`).
2. **Staging (`src/gpu/luni_staging.pas`)**:
   - Portado de `crates/rune-staging/src/buffer.rs`: `PaddedRowBytes` (alinhamento de 256 bytes), `NextCapPow2` (crescimento em potência de 2 para VBOs de instâncias), `UnpadRows`.
3. **Renderizador GPU OpenGL 3.3 Core (`src/gpu/luni_gpu_gl.pas`)**:
   - `TLuniGlUberRenderer` usando `gl` + `glext` oficiais do FPC (`Load_GL_VERSION_3_3`).
   - Shaders GLSL 330 core (`UberVertexShaderSrc`, `UberFragmentShaderSrc`) portados de `shader.wgsl`:
     - Instancing via VAO + VBO (`glVertexAttribDivisor(0..7, 1)` + `glDrawArraysInstanced(GL_TRIANGLE_STRIP, 0, 4, Count)`).
     - Textura `GL_R8` para o atlas de glifos FreeType (`TLuniTextSystem.AtlasR8`) com upload incremental somente quando `GlyphCount` muda.
     - Textura `GL_RGBA8` para o atlas de imagens (`TLuniImageAtlas.PagePixels`) com upload sob flag `Dirty`.
     - SDF de retângulos arredondados, bordas, clipping e encoding sRGB pré-multiplicado.
4. **Renderizador Escalar CPU `luni_ref.pas`**:
   - Paridade com o shader GPU para `lkRect`, `lkGlyph` (R8 FreeType + fallback 8×8) e `lkImage`, com saída `.png` e `.ppm`.

## Pontes `pascal-anything` associadas

- `pascal/luni_staging_buffer_pas` (`crates/rune-staging/src/buffer.rs`) — `GATE PASS` (9/9), `enabled`

## Próximos passos

- Adicionar backend **Vulkan** (`libvulkan.so.1`) em `src/gpu/luni_gpu_vulkan.pas` e sombras Gaussianas analíticas (`lkShadow`/`lkInset`) + gradientes (`lkGradient`/`lkRadial`) no uber shader GLSL e em `luni_ref`.
