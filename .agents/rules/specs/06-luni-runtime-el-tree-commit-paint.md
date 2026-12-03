---
description: Spec 06 — luni_el, TLuniRuntime, ciclo Measurement -> Measured -> Apply, hit-test, foco, ponteiro e scroll.
alwaysApply: false
---

# Spec 06: `luni_el` e `TLuniRuntime` — Árvore Declarativa e Runtime Retido

## Escopo e Origem em Rune

- `rune/el`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune/src/el/`
- `rune/runtime`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune/src/runtime/`
- `rune/lib.rs`: facade pública `el()`, `col()`, `row()`, `text()`, `Env`, `Runtime`.

## Capacidades e Contratos Pascal (`src/runtime/`)

1. **Construtores Declarativos (`luni_el.pas`)**:
   - `TEl` com interface encadeável (fluent builder):
     - `LuniEl`, `LuniCol`, `LuniRow`, `LuniText(const S: string)`, `LuniPixels(const Pix: TLuniPixels)`
     - Métodos: `.Key(...)`, `.Size(W, H)`, `.WFull`, `.HFull`, `.Center`, `.JustifyBetween`, `.Gap(V)`, `.Padding(V)`, `.Radius(R)`, `.Fill(C)`, `.HoverFill(C)`, `.Gradient(Top, Bottom)`, `.Shadow(OffsetY, Sigma, C)`, `.Border(W, C)`, `.Color(C)`, `.Font(Style)`, `.Wrap(B)`, `.MaxW(W)`, `.ClipContent(B)`, `.ScrollY(B)`, `.Absolute(X, Y)`, `.Role(R)`, `.Lbl(L)`, `.Checked(B)`, `.Focusable(B)`, `.Motion(S)`, `.OnPress(Handler)`, `.OnPressTx(Handler, var Tx: TLuniTx)`, `.OnKey(Handler)`, `.OnKeyTx(Handler -> Boolean)`, `.OnDrag(Handler, var Drag, var Tx)`, `.OnFocusChange(Handler, Focused, var Tx)`, `.Child(C)`.
     - `TLuniTx` (`luni_tx.pas`): subconjunto de `rune::Tx` — `TxInstant`, `TxAnimated`, `TxSettle`, `TxLiveOnly`, `TxSetMotion`, `MergeCommit`, `press_point` via `PressX`/`PressY`.
2. **Runtime Retido (`luni_runtime.pas`)**:
   - **Passo 1 (`Frame(dt)` / `CatchUpMotion`)**: avança clock virtual/real e atualiza poses de molas ativas antes de callbacks.
   - **Passo 2 (`Measure`)**: executa `View(State, Cx)` → achata `TEl` em nós retidos (`TRetainedNode`) — preservando `FlexShrink = 0` para filhos de containers `.ScrollY(True)` — → mede texto → executa `TLuniLayoutStore.ComputeLayout(W, H)` produzindo `TLuniMeasured`.
   - **Passo 3 (`Apply`)**: reconcilia nós por `Key` / posição estrutural no `TAnimationStore` (retarget automático de posição/tamanho/fill/radius com a mola declarada em `.Motion(...)`, preservando velocidade contínua!) e calcula limites de rolagem (`FScrolls[SIdx].MaxY`) por container `.ScrollY`.
   - **Passo 4 (`StepMotion` + `Build`)**: amostra posições/cores/raios/scroll correntes, propaga clipping hierárquico (`ClipX0..ClipY1`) aos filhos em pintura e hit-test, constrói instâncias `TLuniInstance` em pixels físicos (`Points * Scale`).
   - **Interação**: `Find(Key, out X, out Y)`, `Presented(Key, out Rect)`, `PointerMove(X, Y)`, `PointerDown(X, Y)`, `PointerUp(X, Y)`, `PointerWheel(X, Y, DeltaX, DeltaY)`, `KeyDown(...)`, `CycleFocus(...)`, `ScrollOffset(Key)`, `ScrollMax(Key)`, `Pressing`.
   - **Semântica de ponteiro (fatia Rune `pointer_dispatch_tests`)**: release dispara `on_press`/`on_press_tx`; captura mantém `on_drag` em Down/Move/Up com `Drag.Data` preservado; foco blur ao clicar fora; `on_key_tx` que retorna `true` consome a tecla.
   - **Invariante crítica (paridade `examples/hello`)**: Ao clicar no switch, `State.On` muda, o `knob` retargeta `x` de `2.0` para `18.0` com mola `SPRING_SNAPPY` e viaja continuamente ao longo dos frames (`off < mid < on`, chegando em `off + 16.0` ao assentar).

## Decisões tomadas

| Decisão | Racional |
|---|---|
| Separação `Measure -> Measured -> Apply` | Espelha o invariante de `crates/rune/src/runtime/commit/` garantindo que a view nunca mute a cena no meio do cálculo de layout. |
| Sem herança LCL (`TWinControl`) | `TEl` é um nó de dados leve; apenas `TLuniRuntime` retém estado entre frames. |
