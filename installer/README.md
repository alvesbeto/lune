# Luni Lazarus installer

Installs `lunilib.lpk`, `LuniComponents`, and `LuniDesign` into a chosen Lazarus IDE tree. May trigger a **Lazarus rebuild** (same expectation as other third-party component suites).

## Detect installations

```bash
./detect_lazarus.sh
```

Prints one path per line. Sources:

- Linux: `~/.lazarus`, `/usr/share/lazarus`, `/usr/local/share/lazarus`, `$LAZARUS_DIR`
- macOS: `/Applications/Lazarus.app/Contents/MacOS/lazarus`, `~/Applications/...`
- Windows: run `detect_lazarus.ps1` (phase P3)

## Install (POSIX)

```bash
chmod +x luni-setup detect_lazarus.sh
./luni-setup
```

The script runs `lazbuild` on `lunilib.lpk`, `luni_components.lpk`, and `luni_design.lpk`, copies the **Luni Application** template into `~/.lazarus/project_templates/`, and prompts before IDE rebuild.

Windows: `.\luni-setup.ps1 -LazarusDir 'C:\lazarus'`

## Install (manual)

```bash
export LAZARUS_DIR=/path/to/lazarus
"$LAZARUS_DIR/lazbuild" lunilib.lpk
"$LAZARUS_DIR/lazbuild" packages/luni_components/luni_components.lpk
"$LAZARUS_DIR/lazbuild" packages/luni_design/luni_design.lpk
# Package → Open package file → LuniDesign → Install → Rebuild IDE
```

See Spec 11 (`.agents/rules/specs/11-luni-lazarus-components-installer.md`) for the full flow and SDD sync rules.