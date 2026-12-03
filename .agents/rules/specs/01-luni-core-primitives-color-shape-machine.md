---
description: Spec 01 — luni_core (Color, OKLCH, P3, Gradient, Tok, Theme, Machine, Shape, Task, Latest, Live, Tracked).
alwaysApply: false
---

# Spec 01: `luni_core` — Primitivas Fundamentais

## Escopo e Origem em Rune

- Origem: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-core/src/` (49 arquivos, ~12.587 LOC).
- Módulos principais: `color.rs`, `gradient.rs`, `tok.rs`, `theme.rs`, `machine.rs`, `shape.rs`, `tracked.rs`, `live.rs`, `latest.rs`, `task.rs`, `growth.rs`, `marks.rs`, `dirs.rs`, `prefs.rs`, `time.rs`.

## Capacidades e Contratos Pascal (`src/core/`)

1. **`luni_core_color.pas`**:
   - `TColorLuni = packed record r, g, b, a: Single; end;` em **linear sRGB** com alpha reto (straight alpha).
   - Construtores: `LuniRgba`, `Oklch(l, c, h)`, `Oklcha(l, c, h, a)`, `OklchWide`, `OklchaWide`, `ColorP3`, `ColorP3A`, `ColorHex(const S: string; out C: TColorLuni): Boolean` (suporta `#rgb`, `#rrggbb`, `#rrggbbaa`).
   - Operações: `ColorAlpha`, `ColorMix` (interpolação linear), `ColorToOklab`, `ColorFromOklab`, `ColorFromOklabUnclamped`, `ColorToP3`, `ColorPremul`, `ColorPremulSrgb`, `ColorBrightness`, `ColorLuminance`, `ColorToHex`, `ColorOver(Top, Bottom)`.
   - Conversões de espaço de cor compartilhadas com `luni_motion`: `SrgbDecode`, `SrgbEncode`, `LinearToOklab`, `OklabToLinear` (matrizes exatas de Björn Ottosson).
2. **`luni_core_tok.pas`**:
   - Espaçamento: `SPACE_S1 = 4.0`, `SPACE_S2 = 8.0`, `SPACE_S3 = 12.0`, `SPACE_S6 = 24.0`.
   - Raios: `RADIUS_SM = 6.0`, `RADIUS_MD = 8.0`, `RADIUS_LG = 12.0`.
   - Tipografia: `TLuniFamily`, `TLuniOpticalSize`, `TLuniTextStyle`, presets `TYPE_BODY`, `TYPE_LABEL`, `TYPE_SECTION`, `TYPE_TITLE`, `TYPE_MONO_CAPTION`.
   - Tema semântico: `TLuniTokTheme`, `TokTheme(Dark: Boolean)`, `TokAccent(Index: Integer; Dark: Boolean)`.
3. **`luni_core_machine.pas`**:
   - `TLuniAttempt = type LongWord;` e `TLuniSeq` com `Next: TLuniAttempt` e `Current: TLuniAttempt` para fencing de timers/requisições assíncronas (evita stale timer callbacks).
4. **`luni_core_theme.pas` / `luni_core_shape.pas` / `luni_core_task.pas` / `luni_core_latest.pas` / `luni_core_live.pas`** (Fases incrementais):
   - Temas JSON com compensação `srgb_equivalent` para blending em luz linear.
   - `TShape`/`TPath` vetorial com `svg_path` e triangulação planar.
   - Pool de workers FCL (`TThread`), `TLatest` (latest-wins com descarte de respostas antigas), `TLive<T>` e `TTrackedReads`.

## Decisões tomadas

| Decisão | Racional |
|---|---|
| `Color` sempre armazenado em linear sRGB | Mantém paridade matemática exata com `rune-core::Color` e shaders `uber`. |
| Animação de cor em OKLab pré-multiplicado | Evita acinzentamento em transições de matiz e escurecimento em fade-out (`value.rs` §Color). |
| `TColorLuni` como `record` de 4 `Single`s (16 bytes) | Zero alocação heap e layout compatível com arrays de lanes. |

## Alternativas rejeitadas

- **Usar `TColor` / `TAlphaColor` da LCL/RTL (`$BBGGRR` inteiro 8-bit)** — descartado porque perde precisão linear HDR/Display P3 e diverge completamente da matemática OKLab/sRGB do Rune.

## Pontes `pascal-anything` associadas

- `pascal/luni_core_color_pas` (`crates/rune-core/src/color.rs`)
- `pascal/luni_core_tok_pas` (`crates/rune-core/src/tok.rs`)
