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

The script builds runtime packages (FPC), registers package links, compiles **LuniDesign**, rebuilds the Lazarus IDE via `lazbuild --build-ide`, and copies the **Luni Application** template into `~/.lazarus/project_templates/`.

Environment notes:

- If `~/.fpc.cfg` points at a custom FPC tree (e.g. `~/fpc-3.2.2`), the installer temporarily uses `/etc/fpc.cfg` for IDE rebuilds (restored afterward).
- IDE rebuild needs GTK 2 development libraries on Debian/Ubuntu: `sudo apt install libgtk2.0-dev libgdk-pixbuf-2.0-dev` (on older releases the pixbuf package may be `libgdk-pixbuf2.0-dev`). Without them, design units still compile; finish with **Package → LuniDesign → Install → Rebuild IDE** after installing the libs.

Non-interactive full install:

```bash
export LUNI_SETUP_SKIP_CONFIRM=1
# Optional: install libgtk2.0-dev without typing sudo (CI / automation only)
export LUNI_SETUP_INSTALL_APT_DEPS=1
export LUNI_SETUP_SUDO_PASSWORD='your-sudo-password'
# Or: export LUNI_SETUP_SUDO_PASSWORD_FILE=/run/secrets/sudo   # file mode 600, single line
./luni-setup
```

`LUNI_SETUP_INSTALL_APT_DEPS=1` forces apt when GTK dev libs are missing; with `LUNI_SETUP_SKIP_CONFIRM=1` apt is attempted automatically if `sudo -n` works or a password is provided. Do not commit passwords or log files containing them.

Windows: `.\luni-setup.ps1 -LazarusDir 'C:\lazarus'`

## Install (manual)

```bash
export LAZARUS_DIR=/path/to/lazarus
"$LAZARUS_DIR/lazbuild" lunilib.lpk
"$LAZARUS_DIR/lazbuild" packages/luni_components/luni_components.lpk
"$LAZARUS_DIR/lazbuild" packages/luni_design/luni_design.lpk
# Package → Open package file → LuniDesign → Install → Rebuild IDE
```

If Lazarus shows **“pacote LuniDesign instalado, mas nenhum arquivo .lpk válido”** or **“Incapaz de abrir o pacote LuniDesign”**, the IDE rebuild was interrupted and package paths in `~/.lazarus` are inconsistent. Run:

```bash
./scripts/lazarus-repair-ide-state.sh
```

(The repair script restores `.lpk` paths in `packagefiles.xml` and clears half-installed IDE flags.)

Then open Lazarus and complete install with `LUNI_LAZARUS_REBUILD_IDE=1` (and GTK dev libs / sudo password vars if needed).

See Spec 11 (`.agents/rules/specs/11-luni-lazarus-components-installer.md`) for the full flow and SDD sync rules.