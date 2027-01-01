---
description: Spec 04 — luni_text e luni_image (Shaping, FreeType/Fontconfig, R8 glyph atlas, ImageAtlas shelf allocator, linear mips e codecs PNG/JPEG/BMP).
alwaysApply: false
---

# Spec 04: `luni_text` e `luni_image` — Pipeline de Texto e Imagens

## Escopo e Origem em Rune

- Origem `rune-text`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-text/src/`
- Origem `rune-image`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-image/src/`

## Capacidades e Contratos Entregues (`src/image/`, `src/text/`)

1. **`luni_image` (`src/image/`)**:
   - `luni_image_place.pas`: `ImageRect` (`sfFit`/`sfFill`/`sfScaleDown`, `iaStart`/`iaCenter`/`iaEnd`, `Unscaled`), `ScaledDimensions`, `DownsampleRgbaLinear` (area-resampling em luz linear pré-multiplicada). `sfScaleDown` mantém 1:1 quando a imagem cabe e reduz como `sfFit` quando estoura.
   - `luni_image_shelf.pas`: alocador vertical em bandas `TShelves` com coalescência de faixas horizontais livres, coalescência de bandas vazias e retração de `UsedRows`.
   - `luni_image.pas`: `TLuniPixels` com hash de conteúdo FNV-1a 64-bit, `TLuniImageAtlas` (2048×2048 RGBA8 com deduplicação por hash), decodificação PNG/JPEG/BMP via FCL (`FPReadPNG`, `FPReadJPEG`, `FPReadBMP`), exportação PNG via `FPWritePNG`, e amostragem `ifLinear` (bilinear) / `ifNearest`.
2. **`luni_text` (`src/text/`)**:
   - `luni_text_layout.pas`: decodificação UTF-8 (`NextUtf8CodePoint`), quebra gulosa de linhas (`MeasureTextLines`) e cálculo de caixa com avanço variável por glifo.
   - `luni_text.pas`: `TLuniTextSystem` usando pacotes oficiais FPC `freetypehdyn` (`libfreetype.so.6`) e `libfontconfig` (`libfontconfig.so.1`) para descoberta de fontes do sistema (`sans` regular/bold e `monospace`), rasterização R8 em `TShelves` (atlas 1024×1024) e posicionamento por baseline/bearing (`LayoutPositioned`), com fallback determinístico 8×8 em ambientes sem FreeType.

## Decisões tomadas

| Decisão | Racional |
|---|---|
| Usar `freetypehdyn`, `libfontconfig` e `fcl-image` oficiais do FPC | Zero dependências LCL, carregamento dinâmico tolerante a ambientes mínimos e codecs PNG/JPEG/BMP nativos em Pascal. |
| Atlas de glifos R8 e atlas de imagens RGBA8 compartilhando `TShelves` | Reaproveita o mesmo alocador verificado por gate (`luni_image_shelf_pas`), evitando fragmentação e duplicação de lógica. |

## Pontes `pascal-anything` associadas

- `pascal/luni_image_place_pas` (`crates/rune-image/src/place.rs`) — `GATE PASS` (7/7), `enabled`
- `pascal/luni_image_shelf_pas` (`crates/rune-image/src/shelf.rs`) — `GATE PASS` (3/3), `enabled`
- `pascal/luni_text_layout_pas` (`crates/rune-text/src/measure.rs`) — `GATE PASS` (3/3), `enabled`

## Próximos passos

- Adicionar curvas quadráticas em banda (`Windfoil` outlines) e shaping complexo HarfBuzz (liga/kerning/bidi) na Fase 3.
- Adicionar decodificação SVG/WebP e geração completa de cadeia de mipmaps em `TLuniImageAtlas`.
