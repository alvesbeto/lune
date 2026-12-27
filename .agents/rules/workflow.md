---
description: Protocolo SDD do Luni — design-first, loop pascal-anything, context anchoring e feedback flywheel.
alwaysApply: true
---

# Protocolo de Desenvolvimento SDD — Luni

## Fluxo Obrigatório por Feature / Subsistema

1. **Priming**: ler `index.md`, `projeto.md`, `pascal/arquitetura.md` e a spec correspondente em `specs/`.
2. **Inspeção do Upstream**: ler o código-fonte original correspondente em `/home/beto/Documentos/dev/Repositorios/rune/crates/<crate>/src/` — nunca inventar comportamento de memória.
3. **Design-first**:
   - **Capacidades**: o que a unit/subsistema entrega na stack Luni;
   - **Componentes**: units Pascal e pontes `pascal/<nome>_pas`;
   - **Interações**: fluxo de dados (`El -> Measure -> Apply -> Motion -> Paint -> Render`);
   - **Contratos**: assinaturas, `record`/`class`, tolerâncias numéricas e casos de erro.
4. **Loop `pascal-anything`**:
   - `bridge` → `record` (ou `--inputs` com oracle fiel ao Rust) → `src/port.pas` + `harness.lpr` → `build` → `diff` → `gate` → `report` → `enable`.
5. **Context Anchoring**:
   - Atualizar a spec do subsistema em `.agents/rules/specs/`, a matriz `09-parity-matrix-and-pascal-anything-gates.md` e registrar novos ADRs em `.agents/rules/adrs/` sempre que houver decisão arquitetural.

## Sincronização Lazarus (componentes / instalador)

Ao alterar qualquer componente em `packages/luni_components`, registro, `.lunefm`, template de projeto ou `installer/`:

1. Aplicar checklist da **Spec 11** (§ Sincronização SDD).
2. Atualizar `docs/lcl-luni-property-parity.md` na mesma entrega.
3. `lazbuild` dos `.lpk` afetados quando `lazbuild` estiver no PATH.

## Critérios de Aceite

- Compilação limpa com `fpc` (`0` erros, sem dependência de LCL no **app Luni**).
- `pascal-anything gate` em `GATE PASS` para todas as pontes alteradas.
- Execução headless (`--tree` e `--snap`) verificada após mudanças de runtime/render/examples.
- Nenhuma divergência silenciosa: diferenças intencionais documentadas em `known-diffs.jsonl`.
