# Lazarus packages (Lunilib, components, design)

## Never use `luni.pas` at the repository root

Lazarus derives the **package main source** from the **`.lpk` filename**:

| `.lpk` file | Main source Lazarus compiles |
| --- | --- |
| `lunilib.lpk` | `lunilib.pas` |
| `luni.lpk` (old) | `luni.pas` ← **conflicts with unit `luni` in `src/luni.pas`** |

If a root `luni.pas` exists, Lazarus **overwrites** it with an empty stub before compile. That can:

- wipe the real facade, or
- compile only the stub (one empty `.ppu`).

**Do not** symlink `luni.pas` → `src/luni.pas`.

## Layout

| Artifact | Role |
| --- | --- |
| `lunilib.lpk` | Runtime package (motor); internal name **Lunilib** |
| `lunilib.pas` | Driver unit `Lunilib` with `uses luni` → builds `src/luni.pas` |
| `src/luni.pas` | Public API unit `luni` (unchanged for apps and `build.sh`) |
| `packaging/lazarus/*.driver.pas` | Canonical drivers copied by `scripts/gen-lunilib-pas.sh` |
| `packages/luni_components/` | TLuni* runtime components |
| `packages/luni_design/` | IDE palette, canvas, wizard |

All three `.lpk` files use `<AutoUpdate Value="Manually"/>` so the IDE does not rewrite search paths unexpectedly. Package **main** sources are still refreshed from `packaging/lazarus/` via the gen script before CLI builds.

## Build (CLI)

```bash
chmod +x scripts/*.sh installer/*
./scripts/lazarus-build-packages.sh
```

This compiles **Lunilib** and **LuniComponents** with FPC. FPC may report only ~16 lines for the package driver when `.ppu` files are already up to date — that is normal.

**Do not** rely on CLI `lazbuild` for `LuniDesign`: it tends to compile only the empty package driver (~12 lines) instead of `luni_design_reg`, canvas, and wizard. Install design-time from the IDE (below).

Installer: `./installer/luni-setup` (runtime packages via FPC; design still via IDE).

## IDE

1. `./scripts/gen-lunilib-pas.sh` (if any `luni_*.pas` driver looks like a 12-line Lazarus stub)
2. **Package → Open →** `lunilib.lpk` → Compile  
3. `packages/luni_components/luni_components.lpk` → Compile  
4. `packages/luni_design/luni_design.lpk` → **Compile → Install → Rebuild IDE**  

If main `.pas` files look like empty Lazarus stubs, run:

```bash
./scripts/gen-lunilib-pas.sh
```

## CI / guardrails

`scripts/verify-lazarus-packages.sh` checks `src/luni.pas` size, absence of a stub `luni.pas`, and that `luni.ppu` was produced.