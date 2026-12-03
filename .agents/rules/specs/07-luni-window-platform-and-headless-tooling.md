---
description: Spec 07 — Zero-LCL native window hosts (X11/GLX, Wayland, Win32/Cocoa targets), native menus/tray, AccessKit/AT-SPI2 accessibility, and headless CLI tooling.
alwaysApply: false
---

# Spec 07: Native Window Hosts, Accessibility, Menus & Headless Tooling

## Scope and Origin in Rune

- `rune/window`, `rune/platform`, `rune/overlay`, `rune/a11y`, `rune/tooling` in `/home/beto/Documentos/dev/Repositorios/rune/crates/rune/src/`.

## Delivered Capabilities (`src/platform/`, `src/runtime/`, `src/tooling/`)

1. **Zero-LCL Linux X11 + GLX Window Host (`src/platform/luni_window_x11.pas`)**:
   - Uses FPC `x`, `xlib`, `xutil`, `keysym`, `gl`, `glx` directly without GTK/Qt/LCL.
   - Handles `ConfigureNotify`, mouse buttons (`Button1..Button5` wheel), XIM UTF-8 input, modifier keys, clipboard (`CLIPBOARD`/`PRIMARY`), `XdndEnter`/`XdndDrop`/`XdndSelection` file drops, and `glXSwapBuffers`.
2. **Wayland Host & Probe (`src/platform/luni_window_wayland.pas`)**:
   - Dynamically loads `libwayland-client.so.0` and `libwayland-egl.so.1` via `dynlibs`, exposes `ProbeWaylandHost` (`TWaylandProbeInfo`), and `RunWaylandWindow`.
3. **Cross-Platform Backend Dispatcher & Menu/Tray Specs (`src/platform/luni_platform_host.pas`, `src/platform/luni_platform_dialogs.pas`)**:
   - `DetectPlatformBackend`, `PlatformBackendName`, and `RunPlatformWindow(pbAuto, ...)` dispatching Linux Wayland/X11 with explicit `pbWin32` and `pbCocoa` targets.
   - Structured menu bar and tray icon builders (`MenuNew`, `MenuAddItem`, `MenuAddSeparator`, `MenuTriggerById`, `TrayNew`) plus native file picker dialogs (`PickOpenFile`/`PickSaveFile`).
4. **AccessKit / AT-SPI2 Semantic Tree (`src/runtime/luni_a11y.pas`)**:
   - `BuildA11yTree(RT)` mapping runtime node snapshots into `TA11yRole` (`window`, `group`, `button`, `switch`, `checkbox`, `radioButton`, `textInput`, `slider`, `tab`, `dialog`, `staticText`, `status`), `ExportA11yTreeJson(RT)`, `TriggerA11yPress(RT, Key)`, and `ProbeA11yPlatform` (`libatspi.so.0` / `libdbus-1.so.3`).
5. **Headless Inspection & Unified Launch (`src/tooling/luni_tooling.pas`)**:
   - Supports `--tree`, `--a11y`, `--snap <out.png|out.ppm>`, `--scene <name>`, `--tap <key>`, `--frames N`, `--scale S`, `--light`/`--dark`, and `--window-frames N` automated GPU window smoke testing.

## Key Design Decisions

| Decision | Rationale |
|---|---|
| Direct X11/GLX + dynamic Wayland & AT-SPI2 via `dynlibs` | Avoids LCL/GTK/Qt dependencies while running natively on standard Linux desktops and compiling cleanly when optional shared libraries are absent. |
| Structured `TLuniMenuSpec` / `TLuniTraySpec` + `BuildA11yTree` | Preserves semantic parity with `rune` while isolating OS menu/tray and screen-reader transport details behind clean Free Pascal records. |
