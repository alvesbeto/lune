# AGENTS.md

Instruções canônicas de governança, SDD (Spec-Driven Development) e portabilidade para o projeto **Luni** — port integral em Free Pascal do framework gráfico nativo **Rune** (`https://github.com/anomalyco/rune`), utilizando `pascal-anything` (`https://github.com/alvesbeto/pascal-anything`).

## Regra Fundamental de UI (Zero LCL)

**Luni É uma nova interface gráfica nativa (GPU/Software-rendered), não uma aplicação Lazarus LCL.**
- **PROIBIDO** depender de `LCL`, `Forms`, `Controls`, `StdCtrls`, `ExtCtrls`, `ComCtrls`, `Menus`, `Dialogs`, `.lfm` ou `lazbuild` para os módulos do framework.
- Use exclusivamente Free Pascal (`{$mode objfpc}{$H+}`), RTL/FCL (`Classes`, `SysUtils`, `Math`, `Generics.Collections`, `fpjson`, `jsonparser`, `SyncObjs`) e backends nativos diretos (X11/Wayland/Win32/Cocoa, OpenGL/Vulkan, FreeType/Fontconfig, + renderizador de referência em CPU `luni_ref` para modo headless).

## Fonte Canônica Única (`.agents/`)

1. `.agents/rules/index.md` — ponto de entrada obrigatório, leis inegociáveis e roteamento.
2. `.agents/rules/projeto.md` — identidade, glossário de domínio (Rune → Luni), pastas e comandos.
3. `.agents/rules/workflow.md` — protocolo SDD (`design-first`, context anchoring, feedback flywheel).
4. `.agents/rules/pascal/arquitetura.md` — arquitetura Pascal pura (sem LCL) e integração com `pascal-anything`.
5. `.agents/rules/adrs/` — Architecture Decision Records (`ADR-NNNN-*.mdc`).
6. `.agents/rules/specs/` — Especificações de subsistemas e matriz de paridade (`00-*.md` a `09-*.md`).
7. `pascal/RULES.md` e `PLAN.md` — regras e plano de migração gerenciados pelo `pascal-anything`.

## Loop de Portabilidade (`pascal-anything`)

1. Consultar `PLAN.md` e `.agents/rules/specs/00-master-roadmap-and-crate-mapping.md`.
2. `pascal-anything bridge /home/beto/Documentos/dev/Repositorios/rune <unit> --out pascal/<pkg>_pas --end-state replace`
3. Preencher `cases.jsonl` (com referência exata da semântica Rust do upstream `rune`).
4. Implementar `src/port.pas` e conectar `harness.lpr`.
5. `pascal-anything build pascal/<pkg>_pas` → `pascal-anything diff pascal/<pkg>_pas` → `pascal-anything gate pascal/<pkg>_pas` → `pascal-anything report pascal/<pkg>_pas` → `pascal-anything enable pascal/<pkg>_pas`.
6. Integrar a unit validada em `src/` e atualizar `.agents/rules/specs/09-parity-matrix-and-pascal-anything-gates.md`.

## Sync upstream (OpenBot)

- Rotina `lune-upstream-sync` segue `docs/upstream-sync-playbook.md`.
- **Pascal em primeiro lugar:** todo PORT vira `src/luni_*.pas` (e ponte `pascal/*_pas` com gate); Rune/cpui são só leitura — sem Rust no produto nem segunda implementação em script.

## Comandos

```bash
./build.sh
./bin/hello --tree
./bin/hello --snap hello.ppm --scene on
pascal-anything gate pascal/luni_core_color_pas
pascal-anything log .
```
