# ADRs — Decisões de Arquitetura do Luni

Registro histórico de decisões arquiteturais do projeto **Luni** (port Pascal de `anomalyco/rune`).

## Índice

- [ADR-0001](ADR-0001-zero-lcl-framework-proprio-gpu-software.mdc) — Zero Lazarus LCL: framework gráfico próprio nativo GPU/CPU.
- [ADR-0002](ADR-0002-estrategia-migracao-pascal-anything.mdc) — Migração incremental e verificação comportamental com `pascal-anything`.
- [ADR-0003](ADR-0003-arquitetura-camadas-crates-para-units.mdc) — Mapeamento das 26 crates de Rune para units e pacotes Free Pascal.
- [ADR-0004](ADR-0004-headless-agent-tooling-snap-tree-script.mdc) — Execução headless de primeira classe (`--snap`, `--tree`, `--script`, `--trace`).
- [ADR-0005](ADR-0005-backend-grafico-vulkan-opengl-cpu-ref.mdc) — Contrato `TLuniInstance` (128B) com backend GPU (Vulkan/OpenGL) e renderizador escalar de referência CPU (`luni_ref`).
- [ADR-0006](ADR-0006-luni-alternativa-lcl-lazarus-design-time.mdc) — Luni como alternativa ao LCL no Lazarus (componentes, `.lunefm`, instalador); runtime do app permanece sem LCL.
