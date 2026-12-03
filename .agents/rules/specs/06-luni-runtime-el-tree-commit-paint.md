---
description: Spec 06 — luni_el, TLuniRuntime, Measure -> Measured -> Apply pipeline, Matched flight, Modal isolation, LiveFloat, Cx, hit-test, focus, pointer and scroll.
alwaysApply: false
---

# Spec 06: `luni_el` & `TLuniRuntime` — Declarative Tree & Retained Runtime

## Scope & Upstream Rune Sources

- `rune/el`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune/src/el/`
- `rune/runtime`: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune/src/runtime/`
- `rune/lib.rs`: public facade `el()`, `col()`, `row()`, `text()`, `Cx`, `Env`, `Runtime`.

## Pascal Contracts (`src/runtime/`)

1. **Declarative Builders (`luni_el.pas`)**:
   - Fluent `TEl` builder with constructors `LuniEl`, `LuniCol`, `LuniRow`, `LuniText(S)`, `LuniPixels(Pix)`, `LuniCanvas(Shape)`.
   - Layout & sizing methods: `.Key(...)`, `.Matched(MatchKey)`, `.Modal(B)`, `.LiveOpacity(Ptr)`, `.LiveOffsetX(Ptr)`, `.LiveOffsetY(Ptr)`, `.W(...)`, `.H(...)`, `.Size(AW, AH)`, `.WFull`, `.HFull`, `.WFrac(...)`, `.HFrac(...)`, `.WrapFlex`, `.EqualColumns(N)`, `.Center`, `.ItemsStart`, `.ItemsCenter`, `.ItemsEnd`, `.JustifyStart`, `.JustifyCenter`, `.JustifyEnd`, `.JustifyBetween`, `.Gap(V)`, `.Padding(V)`, `.Px(V)`, `.Py(V)`, `.Margin(V)`, `.Shrink(V)`, `.ClipContent(B)`, `.ScrollY(B)`, `.Absolute(X, Y)`.
   - Visual & semantic methods: `.Radius(R)`, `.Fill(C)`, `.HoverFill(C)`, `.PressFill(C)`, `.Gradient(Top, Bottom)`, `.RadialGradient(...)`, `.AngledGradient(...)`, `.Shadow(OffsetY, Sigma, C)`, `.InsetShadow(...)`, `.Border(W, C)`, `.HoverBorder(C)`, `.PressBorder(C)`, `.DashedBorder(...)`, `.Shape(S)`, `.Color(C)`, `.Font(Style)`, `.Wrap(B)`, `.MaxW(W)`, `.Role(R)`, `.Lbl(L)`, `.Checked(B)`, `.Focusable(B)`, `.Motion(S)`.
   - Event handlers: `.OnPress(...)`, `.OnPressTx(...)`, `.OnDoublePress(...)`, `.OnSecondaryPress(...)`, `.OnMiddlePress(...)`, `.OnHoverChange(...)`, `.OnPointerMove(...)`, `.OnAnyPress(...)`, `.OnScrollOffset(...)`, `.OnPaste(...)`, `.OnEscape(...)`, `.OnKey(...)`, `.OnKeyTx(...)`, `.OnDrag(...)`, `.OnFocusChange(...)`, `.Child(C)`.
   - `TLuniTx`, `TLuniDrag`, and `TLuniPointerEvent` (`luni_tx.pas`): `TxInstant`, `TxAnimated`, `TxSettle`, `TxLiveOnly`, `TxSetMotion`, `MergeCommit`, `Clicks`, `Escaped`.
2. **Retained Runtime (`luni_runtime.pas`)**:
   - **Step 1 (`Frame(Dt)`)**: advances clock, runs `MeasureAndApply` if dirty, steps all bound `LiveOpacityPtr` / `LiveOffsetXPtr` / `LiveOffsetYPtr` handles via `LiveFloatStep` (zero tree rebuild required), and emits `FInstances`.
   - **Step 2 (`Measure`)**: executes `View(State)`, flattens `TEl` into retained nodes (`FlexShrink = 0` preserved inside `.ScrollY`), computes text layouts, and runs `TLuniLayoutStore.ComputeLayout(W, H)`.
   - **Step 3 (`Apply`)**: reconciles nodes by `StableId`, or when newly mounted with `.Matched(Key)` inherits the previous node's screen-space geometry (`TrackX/Y/W/H/Radius/Fill`) from `FNodes` for smooth cross-tree hero transitions, computes `MaxY` per `ScrollY` container, and animates scalars/colors via `TSpring`.
   - **Step 4 (`Build` & `Cx`)**: samples animated tracks plus `TLiveFloat` offsets/opacity, propagates hierarchical clipping rectangles, and provides `TLuniCx` (`RT.Cx`) + `RT.FindLayout(Key, R)` alongside `RT.Presented(Key, R)`.
   - **Modal & Input Isolation**: `TopModalNodeIdx` restricts both `HitTestInteractive` and `CycleFocus` (`Tab`) to the topmost `.Modal(True)` subtree; `Escape` cancels active `OnDrag` or dispatches the topmost `.OnEscape(...)` handler.
   - **Pointer dispatch (`luni_input_dispatch.pas`)**: `TLuniPointerDispatch` (`pdBatched` default, `RUNE_POINTER_DISPATCH` env override), unified `FActionQueue` (`iakWindowKey`, `iakHoverChange`, `iakAnyPress`, `iakDeliverPress`) drained in FIFO order; `.PressOnDown()` enqueues `on_press` on down; release-click on `PointerUp` (Immediate) or `Frame` (Batched); `SetWindowOnKey` + deferred hover; `HasInputWaiting` / `StepImmediateInput`.

## Design Decisions

| Decision | Rationale |
|---|---|
| Strict `Measure -> Apply -> Step -> Build` separation | Mirrors `crates/rune/src/runtime/commit/` so views cannot mutate retained state mid-layout. |
| Direct `TLiveFloat` pointer bindings | Enables smooth opacity/translation updates per frame without rebuilding the `TEl` tree. |
| Zero LCL `TWinControl` inheritance | `TEl` is a lightweight transient data builder; state persists exclusively in `TLuniRuntime`. |
