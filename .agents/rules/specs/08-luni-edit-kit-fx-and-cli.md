---
description: Spec 08 — luni_edit, luni_kit, luni_fx, luni_mermaid, luni_i18n, luni_highlights, luni_spell, luni_notify, luni_perf, luni_media, luni_knobs, and luni_cli.
alwaysApply: false
---

# Spec 08: Text Editing, UI Kit (`luni_kit`), Subsystems & CLI

## Scope & Upstream Rune Sources

- `rune-edit`, `rune-kit`, `rune-highlights`, `rune-mermaid`, `rune-fx`, `rune-light`, `rune-knobs`, `rune-media`, `rune-i18n`, `rune-notify`, `rune-spell`, `procwatch`/`rune-perf`, `rune-cli`.

## Delivered Subsystems (`src/`, zero LCL)

1. **`luni_edit` (`src/edit/luni_edit.pas`)**: UTF-8 caret/selection (`Anchor`, `Focus`, `SelectedText`, `SelectAll`), `Ctrl+A/C/X/V/Z` via `luni_clipboard`, and 128-step `Undo`/`Redo`.
2. **`luni_highlights`, `luni_spell`, `luni_i18n` (`src/highlights/`, `src/spell/`, `src/i18n/`)**:
   - `luni_highlights`: AOT line tokenizer (`hlPlain`, `hlPascal`, `hlRust`, `hlTypeScript`, `hlJson`, `hlMarkdown`) + theme role palette.
   - `luni_spell`: dynamic `libhunspell-1.7.so.0` + `/usr/share/hunspell` loader (`CheckWord`, `Suggest`, `AddCustomWord`, `CheckText`) with built-in fallback.
   - `luni_i18n`: `Ti18nCatalog` with BCP-47 fallback chain + CLDR plurals/numbers/lists (`pascal/luni_i18n_pas`, `12/12 GATE PASS`).
3. **`luni_fx`, `luni_mermaid`, `luni_notify`, `luni_perf`, `luni_media`, `luni_knobs`**:
   - `luni_fx`: procedural CPU pixel effects (`fxGlow`, `fxPulse`, `fxAurora`, `fxElectric`, `fxChecker`, `fxLinearWash`, `fxLight25D`) -> `TLuniPixels`.
   - `luni_mermaid`: `flowchart TD/LR` and `sequenceDiagram` parser, layered layout, and `TShape` vector renderer.
   - `luni_notify`: `SendDesktopNotification` (`notify-send`) + `TLuniNotifyQueue` with `TLiveFloat` fade-out.
   - `luni_perf`: `/proc/self/statm` RSS, `/proc/self/fd` count, ring-buffered `AvgFrameMs`/`P95FrameMs`/`MaxFrameMs`/`FpsEstimate`, and stall count.
   - `luni_media`: dynamic `libpipewire-0.3.so.0` / `libpulse.so.0` probe (`TLuniAudioDevice`) and `SynthesizeSinePcm`.
   - `luni_knobs`: `TKnobRegistry` float/bool tuning registry + JSON export/import.
4. **`luni_kit` (`src/kit/luni_kit.pas`)**:
   - 26 themable controls composed strictly over `TEl` + tokens + springs + live values: `KitCard`, `KitBadge`, `KitButton`, `KitSwitch`, `KitCheckbox`, `KitRadioItem`, `KitSlider`, `KitProgress`, `KitDivider`, `KitTabItem`, `KitScrollArea`, `KitSegmented`, `KitAccordion`, `KitDialog`, `KitToast`, `KitTextInput`, `KitTooltip`, `KitSelect`, `KitTable`, `KitTreeRow`, `KitBarChart`, `KitCodeView`, `KitSplitDiff`, `KitMarkdownView`, `KitMermaidView`, `KitKnobsPanel`.
5. **`luni_cli` (`src/cli/luni_cli.lpr`) & Packages**:
   - Commands: `new <dir>` (`.lpr` + `build.sh` + `.lpi`), `build`, `check`, `doctor` (checks `fpc`, `lazbuild`, `pascal-anything`, `FreeType`, `Fontconfig`, `HarfBuzz`, `OpenGL`, `X11`, `Vulkan`, `Hunspell`, `PipeWire`/`PulseAudio`), `version`, `help`.
   - Packages: root `luni.lpk` (`FCL`-only, 43 library units, zero LCL) and optional `packages/luni_lcl/luni_lcl.lpk`.
