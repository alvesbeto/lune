---
description: Spec 02 — luni_motion (Spring analítico, Easing/CubicBezier, Decay, Hermite, Layer, AnimationStore, Scene).
alwaysApply: false
---

# Spec 02: `luni_motion` — Motor de Animação Analítico

## Escopo e Origem em Rune

- Origem: `/home/beto/Documentos/dev/Repositorios/rune/crates/rune-motion/src/` (62 arquivos, ~15.571 LOC).
- Módulos principais: `spring.rs`, `easing.rs`, `layer.rs`, `curve.rs`, `value.rs`, `store.rs`, `scene.rs`, `props.rs`, `tokens.rs`, `choreo.rs`.

## Capacidades e Contratos Pascal (`src/motion/`)

1. **`luni_motion_types.pas`**:
   - `TVec2`, `TRectLuni` (animação pelas 4 bordas `[left, top, right, bottom]` para não tremer bordas paradas), `TCorners`, `TSides`, `TTransform` (translate, scale, rotate decompostos), `TBlur`.
   - Conversões `SrgbDecode`, `SrgbEncode`, `LinearToOklab`, `OklabToLinear`.
2. **`luni_motion_easing.pas`**:
   - `TStepPosition = (spStart, spEnd, spNone, spBoth)`
   - `TEasingKind = (ekLinear, ekCubicBezier, ekSteps, ekPiecewise)`
   - `TCubicBezier`: resolução exata estilo WebKit `UnitBezier` (8 iterações Newton-Raphson com fallback de 40 passos de bisseção, `EPS = 1e-7`), retornando `(y, dy/dx)` para retarget contínuo com preservação de velocidade.
   - Presets: `EASE`, `EASE_IN`, `EASE_OUT`, `EASE_IN_OUT`, `ENTER (.2,.8,.2,1)`, `EXIT (.4,0,1,1)`, `OVERSHOOT (.34,1.45,.64,1)`, `DRAW_ON (.45,0,.2,1)`.
3. **`luni_motion_spring.pas`**:
   - `TSpring = record Duration, Bounce: Single; end;` (mesma parametrização SwiftUI `Spring(duration:bounce:)`).
   - `Omega = 2*PI / Duration`, `Zeta = 1 - Bounce` (se `Bounce >= 0`) ou `1 / (1 + Bounce)` (se `Bounce < 0`).
   - Construtores: `SpringNew`, `SpringFromResponse`, `SpringFromOmegaZeta`, `SpringFromStiffnessDamping`, `SpringFromMotion` (`visual_duration * 1.2`).
   - Solução analítica fechada em `TLayer`:
     - `lkCritical` (`|zeta - 1| < 1e-4`): `(A + B*tau) * exp(-omega*tau)`
     - `lkUnder` (`zeta < 1`): `exp(-sigma*tau) * (A*cos(wd*tau) + B*sin(wd*tau))`
     - `lkOver` (`zeta > 1`): `c1*exp(r1*tau) + c2*exp(r2*tau)`
     - `lkDecay`: `A * exp(-k*tau)`
     - `lkTween`: easing + velocidade carregada amortecida `tau*(1-u)^2`
     - `lkPoly`: spline Hermite C1
   - `SettlingDuration` com cap `MAX_SETTLE = 120.0` s e bisseção de 40 passos para `Critical`/`Over`.
   - Presets `SPRING_NONE`, `SPRING_SMOOTH (0.5, 0.0)`, `SPRING_SNAPPY (0.5, 0.15)`, `SPRING_BOUNCY (0.5, 0.3)`.
4. **`luni_motion_store.pas` / `luni_motion_scene.pas`**:
   - `TAnimationStore`: faixas SoA (struct-of-arrays) por `(NodeId, PropId)`, retargeting contínuo sem alocação por frame (modo merge e aditivo), eventos de settle.
   - `TMotionScene`: gerenciamento de presença (nós em saída continuam montados até assentar), animação de layout por bordas, `Presented` por frame.

## Decisões tomadas

| Decisão | Racional |
|---|---|
| Sem integradores numéricos de passo fixo (Euler/RK4) | A solução fechada do Rune permite amostrar em qualquer timestamp `t` (inclusive `catch_up`) sem acúmulo de erro nem dependência de `dt`. |
| `t0` e `end` em `Double` (`f64`), coeficientes em `Single` (`f32`) | Evita perda de precisão em clocks longos mantendo footprint compacto. |

## Pontes `pascal-anything` associadas

- `pascal/luni_motion_spring_pas` (`crates/rune-motion/src/spring.rs`)
- `pascal/luni_motion_easing_pas` (`crates/rune-motion/src/easing.rs`)
