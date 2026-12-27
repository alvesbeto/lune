# AGENTS.md

Instruções canônicas de governança, SDD (Spec-Driven Development) e portabilidade para o projeto **Luni** — port integral em Free Pascal do framework gráfico nativo **Rune** (`https://github.com/anomalyco/rune`), utilizando `pascal-anything` (`https://github.com/alvesbeto/pascal-anything`).

## UI: alternativa ao LCL (ADR-0006)

**Luni** é framework nativo (GPU/software), oferecido no Lazarus como **Luni Application** (formulários `.lunefm`), em paralelo ao template **LCL Application**.

- **Motor (`src/`, `lunilib.lpk`)**: sem LCL no executável. **Nunca** crie `luni.pas` na raiz (ver `docs/lazarus-packages.md`). **Nunca** crie `luni.pas` na raiz do repo (conflito Lazarus); ver `docs/lazarus-packages.md`.
- **Componentes (`packages/luni_components`, paleta `packages/luni_design`)**: propriedades/eventos alinhados ao LCL quando possível; ver `docs/lcl-luni-property-parity.md` e Spec 11.
- **PROIBIDO** `.lfm` em projetos Luni; **permitido** LCL só em design-time/instalador, nunca no link final do app Luni.

## Fonte Canônica Única (`.agents/`)

1. `.agents/rules/index.md` — ponto de entrada obrigatório, leis inegociáveis e roteamento.
2. `.agents/rules/projeto.md` — identidade, glossário de domínio (Rune → Luni), pastas e comandos.
3. `.agents/rules/workflow.md` — protocolo SDD (`design-first`, context anchoring, feedback flywheel).
4. `.agents/rules/pascal/arquitetura.md` — arquitetura Pascal pura (sem LCL) e integração com `pascal-anything`.
5. `.agents/rules/adrs/` — Architecture Decision Records (`ADR-NNNN-*.mdc`).
6. `.agents/rules/specs/` — Especificações de subsistemas (`00-*.md` a `11-*.md`) e matriz de paridade `09`.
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
