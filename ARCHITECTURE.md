# Luni Architecture

Luni is a native Free Pascal UI framework ported from [`anomalyco/rune`](https://github.com/anomalyco/rune) using [`pascal-anything`](https://github.com/alvesbeto/pascal-anything), **without Lazarus LCL UI components**.

## Core Architectural Principles

1. **Zero Lazarus LCL**: Luni owns its entire UI stack—element tree (`TEl`), retained layout (`luni_taffy`), analytic spring motion (`luni_motion`), design tokens (`luni_core`), retained runtime (`TLuniRuntime`), 128-byte uber-quad instance stream (`TLuniInstance`), and CPU/GPU rasterization (`luni_ref` / future Vulkan & OpenGL backends).
2. **Headless-First Verification**: Every Luni application runs identically on a virtual clock without an OS window, supporting `--tree` (retained element inspection) and `--snap` (rasterized visual output).
3. **Commit Boundary (`Measure -> Measured -> Apply`)**: Views construct immutable/transient `TEl` descriptors; `TLuniRuntime` measures and computes layout into a `Measured` snapshot before reconciling retained `TMotionScene` tracks.
4. **SDD Governance**: Full specifications, ADRs, and parity matrices live under `.agents/rules/`.

## Layering

```text
luni_motion  (analytic springs, cubic-bezier easing, OKLab color lanes, AnimationStore)
     │
     ▼
luni_core    (linear sRGB Color, OKLCH, Display P3, Tok, Theme, Machine)
     │
luni_taffy   (retained Flexbox / Block layout store)
     │
     ▼
luni_render  (TLuniInstance 128B ABI, luni_ref scalar CPU SDF & glyph rasterizer)
     │
     ▼
luni_runtime (TEl builder, TLuniRuntime commit/motion/paint/hit-test)
     │
     ▼
luni_tooling (headless --tree / --snap runner)  ──►  luni (public facade)
```

For full crate-by-crate mapping and roadmaps, see [`.agents/rules/specs/00-master-roadmap-and-crate-mapping.md`](.agents/rules/specs/00-master-roadmap-and-crate-mapping.md).
