---
description: Spec 03 — luni_taffy (LayoutStore retido e solver Flexbox / Block / Grid em Pascal puro).
alwaysApply: false
---

# Spec 03: `luni_taffy` — Motor de Layout Retido

## Escopo e Origem em Rune

- Origem: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-taffy/src/` (16 arquivos, ~6.386 LOC) + núcleo de algoritmo Taffy (Flexbox / Block / CSS Grid).

## Capacidades e Contratos Pascal (`src/taffy/`)

1. **Estilos Compactos (`TCompactStyle`)**:
   - `Display`: `dsFlex`, `dsBlock`, `dsGrid`, `dsNone`
   - `Position`: `psRelative`, `psAbsolute`
   - `FlexDirection`: `fdRow`, `fdColumn`, `fdRowReverse`, `fdColumnReverse`
   - `FlexWrap`: `fwNoWrap`, `fwWrap`, `fwWrapReverse`
   - `AlignItems` / `AlignSelf` / `JustifyContent` (`Start`, `End`, `Center`, `Stretch`, `SpaceBetween`, `SpaceAround`, `SpaceEvenly`)
   - `Size`, `MinSize`, `MaxSize` (`TDimension`: Auto / Points / Percent)
   - `Margin`, `Padding`, `Border`, `Inset` (`TEdges`), `Gap` (`TVec2`)
   - `FlexGrow`, `FlexShrink`, `FlexBasis`
2. **Árvore Retida (`TLuniLayoutStore`)**:
   - Armazenamento denso por `TLayoutNodeId` (inteiro/índice em arrays planos), sem ponteiros soltos nem re-alocação por frame quando a topologia não muda.
   - Suporte a função de medição de folha (`TMeasureFunc`: texto, imagem, canvas).
   - Saída por nó: `TLayoutResult` (`Location: TVec2`, `Size: TVec2`, `ContentSize: TVec2`, `Order: LongWord`).
3. **Algoritmo de Layout**:
   - Fase 1 (entregue no vertical slice): Flexbox completo (direção Row/Column, `flex_grow`, `flex_shrink`, `gap`, `padding`, `margin`, `justify_content`, `align_items`, posicionamento `absolute` via `inset`, e `measure` para nós folha como texto) + Block básico.
   - Fase 2 (planejada): CSS Grid tracks (`fr`, `minmax`, `auto-fit`), baseline alignment e cache de subárvore (`taffy` cache slots).

## Decisões tomadas

| Decisão | Racional |
|---|---|
| Solver implementado nativamente em Pascal puro (sem FFI para `taffy` Rust) | Elimina dependência de toolchain Rust para compilação do Luni mantendo compatibilidade total com `fpc`. |
| Layout retido em arrays planos indexados | Espelha o design de `rune-taffy` (`LayoutStore`) reduzindo pressão de heap no `Measure`. |

## Alternativas rejeitadas

- **Bindar `taffy` via C-ABI `libtaffy.so`** — rejeitado para manter o Luni 100% Pascal puro sem binários Rust obrigatórios em tempo de build.

## Pontes `pascal-anything` associadas

- `pascal/luni_taffy_pas` (`crates/rune-taffy/src/lib.rs`)
