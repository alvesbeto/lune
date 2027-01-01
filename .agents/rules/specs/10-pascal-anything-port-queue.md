---
description: Spec 10 — Prioridade de bridges pascal-anything (pós-F1 runtime/input), derivada de analyze + lacunas de paridade.
alwaysApply: false
---

# Spec 10: Fila de Portabilidade `pascal-anything` (Rune → Luni)

**Fonte canônica upstream:** `/home/beto/Documentos/dev/Repositorios/rune` (já clonado).  
**Comando de inventário:** `pascal-anything analyze /home/beto/Documentos/dev/Repositorios/rune` (ordem global ~3.5k unidades `.rs`; abaixo está a **fila curada** para paridade **funcional** desktop Pascal, não a ordem bruta do analyze).

## Legenda de prioridade

| P | Critério |
|:--:|---|
| **P0** | Bloqueia paridade de input/eventos/Tx; espelha `*_tests.rs` do runtime |
| **P1** | Ecossistema app (overlay, virtual list, edit rico) |
| **P2** | Plataforma/GPU completa, kit avançado, web/N/A |

## Fila P0 (próximos bridges recomendados)

| # | Upstream unit | Bridge alvo | Luni `src/` | Cases de referência | Status |
|---:|---|---|---|---|---|
| 1 | `window/pointer_dispatch.rs` + `pointer_dispatch_tests.rs` | `luni_input_dispatch_pas` (estender cases) | `luni_input_dispatch.pas`, `luni_runtime.pas` | FIFO, double-click, extra buttons, Tx shell | **PART** — autoscroll E2E; **`El::virtual_rows` MVP** (`VirtualRows`/`Version` + `FlattenNode` + prepend anchor) |
| 2 | `window/keyboard_dispatch.rs` + `keyboard_dispatch_tests.rs` | estender `luni_input_dispatch_pas` | idem + `KeyDown` queue + `ImePreedit`/`ImeCommit` | batched/immediate/repeat/release/FIFO/chained/shell/polled | **OK gate (31/31)** + E2E shell/polled keys; IME via `TextEditRef` on focused textbox |
| 3 | `runtime/input/touch.rs` (`hold_duration`, `compensated_hold_due`, `step_hold` subset) | `luni_touch_hold_pas` | `luni_touch_hold.pas`, `luni_runtime.pas` | `touch_tests.rs` | **OK gate (26/26)** incl. `hold_step_host`; DirectTimer + ConfirmingTimer + HostContextMenu E2E |
| 4 | `runtime/input/touch.rs` + `touch_machine.rs` | `luni_touch_machine_pas`, `luni_touch_hold_pas` | `luni_touch_machine.pas`, `luni_runtime.ApplyTouchEffectsMask` | `step_touch` / `touch.rs` parity | **OK gate (137/137)** — `OrchestrateTouchSingleMove`/`End`; pan/edge/cancel; PostPinch via `PostPinchContactUpdate` + `tpEnded` (sem efeitos, `touch_pinch_tests`) |
| 4a | `runtime/input/pointer/claim.rs` (`touch_drag_claim`) | `luni_touch_claim_pas` | `luni_touch_claim.pas`, `ResolveTouchDragClaim` + `STEP_EFFECT_CLAIM_DRAG` | `claims_drag_axis_tests.rs` | **OK gate (7/7)** + E2E `TestTouchHorizontalSwipeClaimsPagerDrag` |
| 4b | `runtime/input/autoscroll.rs` | `luni_autoscroll_pas` | `luni_autoscroll.pas`, `luni_runtime.pas` (`MiddleAutoscroll*`) | `state_machine_room_rearms`, pan cursor, deadzone, press ending autoscroll fires `OnAnyPress` (#13796) | **OK gate (13/13)** + E2E scroll/resume/deadzone/unmount/**prepend anchor**/`OnAnyPress` dismiss |
| 5 | `el/tx.rs` + `runtime/cx.rs` | `luni_tx_pas` (expandir) | `luni_tx.pas`, `luni_runtime.pas` | commit merge, `send_key`, focus, urgent | **PART** — `TxFocusKey`, `TxSendKey`, `TxCopy`, `TxSetTitle`, `TxRequestUrgentFrame` + E2E; falta rich clipboard / `copy_then`. Press focus stale (#13920): commit antes do drain, press ignorado se o alvo sumiu/disabled/inert/hidden/fora do modal, foco volta ao dono anterior — E2E `TestStalePressFocus` |
| 6 | `clipboard/tx.rs` | `luni_clipboard_tx_pas` | `luni_clipboard.pas`, `luni_tx.pas` | immediate pointer + keyboard shell | **OK gate (7/7)** + E2E pointer/keyboard `TxCopy`/title/urgent |

## Fila P1

| # | Upstream | Notas |
|---:|---|---|
| 7 | `runtime/virtual_list/*`, `el/virtual_rows.rs`, `el/virtual_list/append.rs` | `VirtualRows` + overscan + append-only scroll; **`luni_virtual_append_pas` (11/11)** + cache de keys / fast-path O(novo); próximo: alturas medidas, `needs_window` edge |
| 8 | `overlay/*` | Modais/sheets estilo Rune |
| 9 | `el/handlers.rs` (`drag_out`, `on_edit`, …) | ~82 handlers `on_*` vs ~20 em Luni |
| 10 | `rune-edit` selection/links | Paridade `TLuniTextEdit` |

## Fila P2

| # | Upstream | Notas |
|---:|---|---|
| 11 | `platform/win32`, `platform/macos` | Hosts nativos |
| 12 | `runtime/web/*` | N/A headless Pascal |
| 13 | `rune-gpu` presentation loop | WSI swapchain |
| 14 | `rune-register`, `psychoscript` | N/A / SPEC |

## Workflow por item (obrigatório)

1. `pascal-anything bridge <repo> <unit> --out pascal/<pkg>_pas --end-state replace`
2. `record` ou `cases.jsonl` derivado de asserções em `*_tests.rs` (com referência à linha do teste Rust).
3. Implementar `src/port.pas` → integrar em `src/` (unit `luni_*` sem LCL).
4. `build` → `diff` → `gate` → `enable`.
5. Teste E2E em `tests/test_luni.lpr` espelhando **nome do teste** upstream quando integração > função pura.

## Divergência analyze vs fila

O `analyze` lista desde `procwatch/alloc.rs` (ordem de dependências genérica). **Não** seguir essa ordem para Luni UI: seguir **Spec 00** fases F1→F3, com **P0** acima injetado antes de CLI/procwatch.