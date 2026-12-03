---
description: Spec 07 — Plataforma nativa sem LCL (X11/GLX, futuro Wayland/Win32/Cocoa), Overlays, A11y e Tooling Headless.
alwaysApply: false
---

# Spec 07: Janelas Nativas (Sem LCL), Acessibilidade e Tooling Headless

## Escopo e Origem em Rune

- `rune/window`, `rune/platform`, `rune/overlay`, `rune/a11y`, `rune/tooling` em `/home/beto/Documentos/dev/Repositorios/rune/crates/rune/src/`.

## Capacidades Entregues (`src/platform/`, `src/tooling/`)

1. **Host Nativo Linux X11 + GLX sem LCL (`src/platform/luni_window_x11.pas`)**:
   - `RunX11Window(Title, RT, MaxFrames, FramesRendered, ErrMsg)`:
     - Usa diretamente `x`, `xlib`, `xutil`, `keysym`, `gl`, `glx` (zero GTK/Qt/LCL).
     - Abre conexão `XOpenDisplay(nil)`, cria janela com `glXChooseVisual` + `XCreateWindow`, registra `WM_DELETE_WINDOW`, mapeia janela e cria contexto `glXCreateContext`.
     - Roteia `ConfigureNotify` (`RT.SetViewport`), `ButtonPress`/`ButtonRelease` (`RT.PointerDown`/`PointerUp`), `KeyPress` (`XK_Escape`) e `ClientMessage`.
     - Executa `TLuniRuntime.Frame(dt)` + `TLuniGlUberRenderer.RenderFrame(...)` + `glXSwapBuffers` (60fps em movimento ativo ou repouso leve quando `not RT.HasActiveMotion`).
2. **Tooling Headless & Launch Unificado (`src/tooling/luni_tooling.pas`)**:
   - Flags headless (`--tree`, `--snap <out.png|out.ppm>`, `--scene <nome>`, `--tap <key>`, `--frames N`, `--scale S`, `--light`/`--dark`) executam sem abrir janela.
   - Sem flags headless, `LuniRun` abre a janela nativa X11/GLX (aceitando `--window-frames N` para smoke tests automatizados).

## Decisões tomadas

| Decisão | Racional |
|---|---|
| X11 + GLX nativo via bindings oficiais `x11` e `opengl` do FPC | Entrega janela nativa com aceleração GPU OpenGL 3.3 e zero dependências LCL. |
| `--window-frames N` para smoke test | Permite validar abertura, render GPU e fechamento de janela X11 real em testes automatizados. |

## Próximos passos

- Adicionar eventos completos de teclado (`KeyEvent`, modificadores, IME XIM), scroll (`Button4`/`Button5`), cursor e suporte nativo Wayland (`libwayland-client`) + Win32.
- Espelhar árvore semântica (`Role`, `Label`, `Checked`) via AT-SPI2 (`src/a11y/`).
