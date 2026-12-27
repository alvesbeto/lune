---
description: Identidade, stack, diretórios, glossário Rune → Luni e comandos do projeto.
alwaysApply: true
---

# Projeto Luni

- **Nome**: `luni` (port Pascal do framework `anomalyco/rune`)
- **Upstream de referência**: `/home/beto/Documentos/dev/Repositorios/rune` (`https://github.com/anomalyco/rune`)
- **Inspiração secundária (CPU UI)**: `https://github.com/DEEIX-AI/cpui` — reaproveitar padrões que não dupliquem o port Rune; ver `docs/upstream-deeix-cpui.json`
- **Sync agendado (OpenBot)**: rotina `lune-upstream-sync` (10:30 e 18:30 America/Sao_Paulo); runbook `docs/upstream-sync-playbook.md` (**Pascal-first** obrigatório); trackers em `docs/upstream-*.json`
- **Ferramenta de migração**: `pascal-anything` (`https://github.com/alvesbeto/pascal-anything`)
- **Stack alvo**: Free Pascal `3.2.2+` (`fpc`, `{$mode objfpc}{$H+}`), RTL/FCL, bindings diretos de plataforma (X11/Wayland/Win32/Cocoa, OpenGL/Vulkan, FreeType/Fontconfig) e renderizador CPU de referência (`luni_ref`). Apps **Luni** sem LCL no `.exe`; **IDE** usa pacotes `luni_components` / `luni_design` (ADR-0006).

## Estrutura de Diretórios

```text
luni/
├── AGENTS.md / GEMINI.md / CLAUDE.md
├── ARCHITECTURE.md
├── docs/
│   ├── upstream-sync-playbook.md
│   ├── upstream-anomalyco-rune.json
│   └── upstream-deeix-cpui.json
├── docs/lcl-luni-property-parity.md
├── installer/                   # detect_lazarus + setup (multi-OS)
├── packages/
│   ├── luni_components/       # TLuni* runtime components
│   ├── luni_design/             # paleta IDE (design-time)
│   ├── luni_lcl/                # ponte legada LCL (evitar em projetos novos)
│   └── ide/project_templates/   # Luni Application vs LCL
├── PLAN.md                      # Plano completo gerado por pascal-anything analyze --whole-app
├── build.sh                     # Compila framework, testes e exemplos via fpc
├── .agents/
│   └── rules/
│       ├── index.md
│       ├── projeto.md
│       ├── workflow.md
│       ├── pascal/arquitetura.md
│       ├── adrs/                # ADR-0001 .. ADR-0005
│       └── specs/               # Specs SDD 00 .. 09 + TEMPLATE.md
├── pascal/
│   ├── RULES.md                 # Regras de port do pascal-anything
│   ├── audit.jsonl              # Trilha imutável de gates/enables
│   └── <crate_unit>_pas/        # Pontes unit-a-unit (port.pas, harness.lpr, cases.jsonl, report/)
├── src/
│   ├── core/                    # luni_core_* (Color/OKLCH, Tok, Theme, Machine, Shape, Task, Latest, Live)
│   ├── motion/                  # luni_motion_* (Spring, Easing, Curve, Layer, AnimationStore, Scene)
│   ├── taffy/                   # luni_taffy_* (CompactStyle, LayoutStore, Flexbox/Block/Grid solver)
│   ├── render/                  # luni_render_* + luni_ref_* (TLuniInstance 128B, CPU rasterizer, GPU backend)
│   ├── runtime/                 # luni_el, luni_runtime (Measurement -> Measured -> Apply, hit-test, input)
│   ├── tooling/                 # luni_tooling (--snap PPM/BMP/PNG, --tree, --script, --trace)
│   └── luni.pas                 # Facade pública única (equivalente a crates/rune/src/lib.rs)
├── examples/
│   └── hello/                   # App mínimo (switch com mola + --snap / --tree headless)
└── tests/                       # Suíte end-to-end em Free Pascal puro
```

## Glossário de Domínio (Rune → Luni)

| Conceito Rune (Rust) | Conceito Luni (Pascal) | Papel |
|---|---|---|
| `El`, `col()`, `el()`, `text()` | `TEl`, `LuniCol`, `LuniEl`, `LuniText` | Nó declarativo imutável/builder da árvore de UI |
| `RuntimeCore` / `Runtime<S>` | `TLuniRuntime` | Runtime retido: clock, `Measure`, `Apply`, `StepMotion`, `Build`, input |
| `Measurement` → `Measured` | `TLuniMeasurement` → `TLuniMeasured` | Fronteira tipada de commit (view + flatten + layout antes de mutar cena) |
| `Instance` (`#[repr(C)]`, 128B) | `TLuniInstance` (`packed record`, 128B) | Registro plano GPU/CPU uber-quad (retângulos, bordas, sombras, glifos, clip) |
| `Spring` / `Curve` / `Scene` | `TSpring` / `TCurve` / `TMotionScene` | Física analítica fechada (`duration`, `bounce`), retarget contínuo e presença |
| `LayoutStore` (`rune-taffy`) | `TLuniLayoutStore` | Layout retido Flexbox / Block / Grid |
| `tok::Theme` / `oklch` | `TLuniTheme` / `Oklch()` | Tokens de design em linear sRGB + animação em OKLab pré-multiplicado |
| `rune::machine` | `TLuniSeq`, `TLuniAttempt` | Máquinas de estado explícitas com tokens de cerca (`Attempt`) contra timers obsoletos |
| `tooling` (`--snap`, `--tree`) | `LuniTooling` | Execução headless com clock virtual, dump de árvore e snapshot rasterizado |

## Comandos Essenciais

```bash
./build.sh
./bin/test_luni
./bin/hello --tree
./bin/hello --snap hello.ppm --scene on
pascal-anything rules .
pascal-anything log .
```
