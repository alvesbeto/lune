---
description: Ponto de entrada obrigatório do SDD do projeto Luni — identidade, roteamento por tarefa e leis inegociáveis.
alwaysApply: true
---

# Índice de Contexto — Luni (Port Pascal de anomalyco/rune)

Este repositório implementa o **Luni**, um framework nativo de interface gráfica renderizada por GPU e software em **Free Pascal puro**, portado de **Rune** (`https://github.com/anomalyco/rune`) com governança SDD e verificação comportamental via **`pascal-anything`** (`https://github.com/alvesbeto/pascal-anything`).

## Camadas de Contexto

| Camada | O que é | Quando ler |
|---|---|---|
| 1. Governança base | `AGENTS.md`, `index.md`, `projeto.md`, `workflow.md` | Sempre |
| 2. Arquitetura Pascal | `pascal/arquitetura.md` + `../../pascal/RULES.md` | Sempre que alterar `src/` ou `pascal/` |
| 3. ADRs | `adrs/README.md` e `adrs/ADR-*.mdc` | Antes de decisões estruturais ou mudanças de backend/pipeline |
| 4. Specs SDD | `specs/00-*.md` … `specs/11-*.md` | Antes de portar ou estender qualquer subsistema |

## Roteamento por tarefa

| Se a tarefa é... | Leia nesta ordem (a partir de `.agents/rules/`) |
|---|---|
| Entender arquitetura geral e crates → units | `projeto.md` → `pascal/arquitetura.md` → `specs/00-master-roadmap-and-crate-mapping.md` |
| Portar nova unit de `rune` via `pascal-anything` | `workflow.md` → `pascal/arquitetura.md` → `specs/10-pascal-anything-port-queue.md` → `specs/09-parity-matrix-and-pascal-anything-gates.md` → spec do subsistema |
| Trabalhar em `luni_core` (cores, tokens, shapes, state machines) | `specs/01-luni-core-primitives-color-shape-machine.md` |
| Trabalhar em `luni_motion` (springs, easing, curves, scene) | `specs/02-luni-motion-springs-scene-choreo.md` |
| Trabalhar em `luni_taffy` (layout Flexbox/Grid/Block) | `specs/03-luni-taffy-retained-layout-engine.md` |
| Trabalhar em `luni_text` / `luni_image` | `specs/04-luni-text-and-image-pipeline.md` |
| Trabalhar em `luni_gpu` / `luni_staging` / `luni_render` / `luni_ref` | `specs/05-luni-gpu-staging-and-renderer.md` |
| Trabalhar em `luni` (`TEl`, `TLuniRuntime`, commit/paint, input) | `specs/06-luni-runtime-el-tree-commit-paint.md` |
| Trabalhar em janela nativa (X11/Wayland/Win32/Cocoa) e headless tooling | `specs/07-luni-window-platform-and-headless-tooling.md` |
| Trabalhar em `luni_edit`, `luni_kit`, `luni_fx`, `luni_cli` | `specs/08-luni-edit-kit-fx-and-cli.md` |
| Componentes Lazarus, `.lunefm`, instalador, Luni vs LCL no novo projeto | `adrs/ADR-0006-*.mdc` → `specs/11-luni-lazarus-components-installer.md` |

## Leis Inegociáveis

1. **Zero LCL no executável Luni**: O motor (`src/`, apps **Luni Application**) não linka LCL. Pacotes **design-time** (`packages/luni_design`) e o instalador podem usar LCL/IDEIntf só no IDE. Formulários Luni usam **`.lunefm`**, não `.lfm`. Ver ADR-0006.
2. **Free Pascal Canônico**: Todas as units usam `{$mode objfpc}{$H+}` (ou `{$mode delphi}` somente se justificado por generic constraints), sem dependências externas desnecessárias além de RTL/FCL e bindings diretos de SO/GPU/Fonte.
3. **Headless-First**: Toda aplicação Luni pode rodar sem janela (`--snap`, `--tree`, `--script`, `--trace`) usando o mesmo `TLuniRuntime` e o renderizador determinístico (`luni_ref` em CPU ou backend GPU offscreen).
4. **Fidelidade ao Upstream (`anomalyco/rune`)**: O repositório de referência em `/home/beto/Documentos/dev/Repositorios/rune` é a fonte da verdade comportamental. Divergências intencionais vão para `known-diffs.jsonl` + ADR.
5. **Gate Obrigatório (`pascal-anything`)**: Nenhuma unit portada é considerada concluída sem `pascal-anything build`, `diff`, `gate` PASS e `report`, com registro em `pascal/audit.jsonl` e `specs/09-parity-matrix-and-pascal-anything-gates.md`.
6. **Lógica não-visual isolada**: Motor matemático, layout, state machines e árvore de elementos não dependem de janelas de SO, mantendo 100% testabilidade em CLI/harness.
