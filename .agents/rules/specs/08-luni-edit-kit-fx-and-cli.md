---
description: Spec 08 — luni_edit, luni_kit, luni_fx, luni_light, luni_mermaid, luni_media e luni_cli.
alwaysApply: false
---

# Spec 08: Edição de Texto, Componentes (`luni_kit`), Efeitos, Mídia e CLI

## Escopo e Origem em Rune

- `rune-edit` (14k LOC), `rune-kit` (123k LOC), `rune-highlights`, `rune-mermaid`, `rune-fx`, `rune-light`, `rune-knobs`, `rune-media`, `rune-i18n`, `rune-notify`, `procwatch`, `rune-perf`, `rune-cli`.

## Capacidades Entregues (`src/edit/`, `src/kit/`, `src/cli/`, `examples/kit_gallery/`)

1. **`luni_edit` (`src/edit/luni_edit.pas`)**:
   - `TLuniTextEdit`: edição de texto UTF-8 com cursor/seleção (`Anchor`, `Focus`), `InsertText`, `Backspace`, `DeleteForward`, navegação (`MoveLeft`, `MoveRight`, `MoveHome`, `MoveEnd` com `ExtendSel`) e pilha de `Undo`/`Redo` limitada a `EDIT_HISTORY_STEPS = 128`.
2. **`luni_kit` (`src/kit/luni_kit.pas`)**:
   - Componentes temáveis 100% compostos sobre `TEl` + `TokTheme` + `TSpring` (zero LCL):
     - `KitCard` (card com borda sutil e sombra Gaussiana analítica)
     - `KitBadge` (pílula translúcida com `TokAccent`)
     - `KitButton` (`kvPrimary` com gradiente vertical + borda + sombra, `kvSecondary`, `kvGhost`, todos com `HoverFill` animado por mola)
     - `KitSwitch` (trilho + knob em mola `SpringSnappy` com `KnobShadow`)
     - `KitCheckbox` (caixa selecionável focável com marca de acento e rótulo)
     - `KitSlider` (trilho de progresso com preenchimento/thumb em mola `SpringSnappy` e botões `.dec`/`.inc`)
     - `KitTabItem` (aba focável com realce ativo e hover animado)
     - `KitScrollArea` (container vertical `.ScrollY(True)` com recorte hierárquico e rolagem via `PointerWheel`)
     - `KitTextInput` + `ApplyKeyToTextEdit` (entrada de texto com foco, borda de acento e Ctrl+Z/Ctrl+Shift+Z)
3. **`luni_cli` (`src/cli/luni_cli.lpr` -> `bin/luni`)**:
   - CLI puro em Free Pascal com comandos `luni doctor` (valida `fpc`, `pascal-anything`, `libfreetype.so.6`, `libfontconfig.so.1`, `libGL.so.1`, `libX11.so.6`, `libvulkan.so.1`), `luni new <dir>` (gera novo app standalone sem LCL pronto para `bash build.sh`), `luni version` e `luni help`.
4. **Showcase (`examples/kit_gallery/kit_gallery.lpr`)**:
   - Demonstra `KitCard`, `KitBadge`, `KitButton`, `KitSwitch`, `KitCheckbox`, `KitSlider`, `KitTabItem`, `KitScrollArea` e `KitTextInput` em modo headless (`--tree`, `--snap`) e janela X11/GLX (`--window-frames`).

## Pontes `pascal-anything` associadas

- `pascal/luni_edit_pas` (`crates/rune-edit/src/history.rs`) — `GATE PASS` (4/4), `enabled`
- `pascal/luni_motion_gesture_pas` (`crates/rune-motion/src/gesture.rs`) — `GATE PASS` (8/8), `enabled`

## Próximos passos

- Expandir `luni_kit` com `SplitDiff`, `MarkdownView`, `Toast` e `Dialog`.
- Adicionar subcomandos `luni build`, `luni test` e `luni snap` delegando para projetos criados via `luni new`.
