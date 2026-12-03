---
description: Arquitetura Pascal pura do Luni — zero LCL, layout de units, convenções FPC e integração com pascal-anything.
alwaysApply: false
---

# Arquitetura Pascal do Luni (Zero LCL)

## Diretriz Central: Sem Lazarus LCL

O **Rune** original não envolve GTK/Qt/Cocoa widgets nativos de formulário — ele desenha sua própria árvore de elementos via GPU/rasterizador próprio, gerenciando layout (Taffy), texto (Parley/outlines), animações (springs analíticas), foco, acessibilidade e janela nativa de baixo nível.

Portanto, no **Luni**:
- **Não usar** `LCL`, `LCLType`, `LCLIntf`, `Forms`, `Controls`, `StdCtrls`, `ExtCtrls`, `Graphics` (do LCL), `Dialogs` ou arquivos `.lfm`.
- **Usar** apenas RTL/FCL padrão do Free Pascal (`SysUtils`, `Classes`, `Math`, `Types`, `Contnrs`, `Generics.Collections`, `fpjson`, `jsonparser`, `SyncObjs`) + units próprias do Luni + bindings de SO/GPU opcionais isolados em `src/platform/` e `src/gpu/`.
- Para compilação, basta `fpc` diretamente (via `build.sh` ou `fpc @extrafpc.cfg`), sem precisar do IDE Lazarus ou de pacotes `.lpk` visuais.

## Camadas de Dependência (DAG Estrito)

```text
luni_motion  (zero dependências além de RTL/Math)
     │
     ├──► luni_core    (Color, OKLCH, Tok, Theme, Machine, Shape, Task, Latest, Live)
     │
luni_taffy   (LayoutStore, CompactStyle, Flex/Block/Grid — independente de janela)
     │
     ├──► luni_render  (TLuniInstance 128B, comandos, atlas, shader contracts, luni_ref CPU rasterizer)
     │         ▲
     └─────────┴──► luni_runtime (TEl, TLuniRuntime, Measure/Apply, hit-test, scroll, focus, pointer)
                         │
                         ├──► luni_tooling (--snap, --tree, --script, --trace)
                         ├──► luni_platform (X11/Wayland/Win32/Cocoa/OpenGL/Vulkan — futuro/modular)
                         └──► luni (facade pública unificada para apps)
```

## Convenções de Código Free Pascal

- Cabeçalho obrigatório em toda unit:
  ```pascal
  unit luni_exemplo;
  {$mode objfpc}{$H+}
  ```
- Tipos de valor compactos (como `TColorLuni`, `TVec2`, `TRectLuni`, `TSpring`, `TLuniInstance`) devem ser `record` (ou `packed record` quando houver contrato binário exato de 128 bytes para GPU/FFI).
- Precisão numérica: usar `Single` onde o contrato GPU/Rune usa `f32` (especialmente em `TLuniInstance` e cores lineares), e `Double` para timestamps (`t0`, `end`, `clock`) exatamente como `f64` em Rune.
- Gerenciamento de memória: árvores declarativas `TEl` têm ciclo de vida previsível por frame (`Measure`/`Flatten` libera/reaproveita nós temporários; o estado retido mora em `TLuniRuntime` sem leaks).
- Nenhuma lógica de plataforma dentro de `core/`, `motion/`, `taffy/` ou `runtime/`.
