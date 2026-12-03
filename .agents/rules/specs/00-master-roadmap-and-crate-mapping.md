---
description: Roadmap mestre e mapeamento completo das 26 crates de anomalyco/rune para units Free Pascal no Luni.
alwaysApply: false
---

# Spec 00: Roadmap Mestre e Mapeamento Rune → Luni

## Escopo e Origem em Rune

Mapeamento integral do workspace `/home/beto/Documentos/dev/Repositorios/rune/Cargo.toml` (26 crates, ~3.357 arquivos `.rs`, ~1,07M LOC) para o ecossistema Free Pascal puro (**sem LCL**).

## Mapa Completo das 26 Crates

| Fase | Crate Upstream (`rune/crates/...`) | Pacote/Units Luni (`src/...`) | Spec SDD | Papel |
|---|---|---|---|---|
| F0 | `rune-motion` | `src/motion/luni_motion_*.pas` | Spec 02 | Springs analíticas, easing, decay, Hermite, `AnimationStore`, `Scene`, `Choreography` |
| F0 | `rune-core` | `src/core/luni_core_*.pas` | Spec 01 | `Color`/OKLCH, `Gradient`, `Theme`, `Tok`, `Machine`, `Shape`, `Task`, `Latest`, `Live`, `Tracked` |
| F0 | `rune-taffy` | `src/taffy/luni_taffy*.pas` | Spec 03 | `CompactStyle`, `LayoutStore`, solver Flexbox / Block / Grid retido |
| F0 | `rune-staging` | `src/render/luni_staging.pas` | Spec 05 | Buffers de staging reutilizáveis por frame e health polling |
| F1 | `rune-ref` + `rune/render` | `src/render/luni_render_types.pas`, `luni_ref.pas` | Spec 05 | `TLuniInstance` (128B), rasterizador CPU de referência, comandos e clip/shadow SDF |
| F1 | `rune` (`el`, `runtime`, `tooling`) | `src/runtime/luni_el.pas`, `luni_runtime.pas`, `src/tooling/luni_tooling.pas`, `src/luni.pas` | Spec 06, 07 | `TEl` builder, `Measurement -> Measured -> Apply`, hit-test, foco/ponteiro, `--snap`/`--tree` |
| F2 | `rune-gpu` | `src/gpu/luni_gpu*.pas` | Spec 05 | Seleção de adaptador, backend Vulkan / OpenGL / Metal / DX12, GPU springs |
| F2 | `rune-image` | `src/image/luni_image*.pas` | Spec 04 | Decodificação PNG/JPEG/SVG/WebP, mipmaps lineares, shelf pixel atlas |
| F2 | `rune-text` | `src/text/luni_text*.pas` | Spec 04 | Font discovery (Fontconfig/DirectWrite/CoreText), shaping, glyph atlas, outline glyphs |
| F3 | `rune` (`window`, `overlay`, `platform`, `a11y`) | `src/platform/luni_window*.pas`, `src/a11y/luni_a11y.pas` | Spec 07 | Janela nativa X11/Wayland/Win32/Cocoa sem LCL, IME, overlays, AT-SPI/UIA/NSAccessibility |
| F3 | `rune-edit` | `src/edit/luni_edit*.pas` | Spec 08 | `TTextEdit` single-line/rich text, undo history, multi-caret, IME, HTML import/export |
| F3 | `rune-spell` | `src/spell/luni_spell.pas` | Spec 08 | Correção ortográfica (Hunspell / NSSpellChecker / ISpellChecker) |
| F4 | `rune-kit` | `src/kit/luni_kit*.pas` | Spec 08 | Biblioteca de componentes temáveis sobre `TEl` (buttons, switches, inputs, tables, split diff, markdown) |
| F4 | `rune-highlights` | `src/highlights/luni_highlights.pas` | Spec 08 | Syntax highlighting (80 linguagens) |
| F4 | `rune-mermaid` | `src/mermaid/luni_mermaid.pas` | Spec 08 | Diagramas nativos flowchart, sequence, state |
| F4 | `rune-fx` / `rune-light` | `src/fx/luni_fx.pas`, `src/light/luni_light.pas` | Spec 08 | Pós-processamento, liquid-metal, iluminação SDF e vidro |
| F5 | `rune-media` | `src/media/luni_media.pas` | Spec 08 | Playback/gravação áudio e vídeo, zero-copy dmabuf / IOSurface / D3D |
| F5 | `rune-i18n` / `rune-notify` / `rune-knobs` | `src/i18n/`, `src/notify/`, `src/knobs/` | Spec 08 | Catálogos i18n, notificações de SO, painel de tuning ao vivo |
| F5 | `procwatch` / `rune-perf` | `src/perf/luni_procwatch.pas`, `luni_perf.pas` | Spec 08 | Contagem de memória/CPU por thread, trace loopback |
| F5 | `rune-cli` / `rune-mac` / `rune-register` / `rune-psychoscript` | `src/cli/luni_cli.lpr`, `src/platform/luni_mac.pas`, etc. | Spec 08 | CLI `luni new/dev/check/doctor`, registro estático, scripting |

## Ordem Topológica de Entrega

1. **Núcleo puro (F0)**: `luni_motion` → `luni_core` → `luni_taffy` (sem SO, sem GPU, 100% testável em `pascal-anything`).
2. **Pipeline Headless (F1)**: `TLuniInstance` + `luni_ref` + `TEl` + `TLuniRuntime` + `luni_tooling` + `examples/hello` rodando `--tree` e `--snap`.
3. **Texto, Imagem e GPU Real (F2)**: `luni_image`, `luni_text`, `luni_gpu` (Vulkan/OpenGL).
4. **Plataforma Nativa sem LCL e Edição (F3)**: `luni_window` (X11/Wayland/Win32), `luni_edit`, `luni_a11y`.
5. **Ecossistema Rico (F4–F5)**: `luni_kit`, `luni_fx`, `luni_light`, `luni_mermaid`, `luni_media`, `luni_cli`.

## Decisões tomadas

| Decisão | Racional |
|---|---|
| Execução vertical desde F0+F1 | Entregar um runtime funcional e verificável (`examples/hello`) antes de atacar os 677k LOC completos de `crates/rune`. |
| Ordem baseada no DAG real de `rune/Cargo.toml` | Evita mocks circulares e permite validar cada crate base via `pascal-anything gate`. |
