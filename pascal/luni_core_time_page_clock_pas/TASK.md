# TASK — port `crates/rune-core/src/time/page_clock.rs` → Free Pascal

- End state: `replace` (replace: delete the original once callers use the Pascal)

1. Read the original unit and fill `src/port.pas` with the same API.
2. Prefer official FPC RTL/FCL and Lazarus LCL; then Lazarus CCR / maintained domain frameworks. No ad-hoc or foreign GUI stacks unless the user asks.
3. For GUI units: apply canonical LCL guidelines (bind `TForm.Menu := MainMenu`, preserve full nested cascaded submenus and separators without flattening, wire `TActionList` (`Action := act...`), use `TStatusBar` with `TStatusPanels`, attach native `TPopupMenu`).
4. `pascal-anything record /home/beto/Documentos/dev/Repositorios/luni/pascal/luni_core_time_page_clock_pas`
5. Wire `harness.lpr` to dispatch each `fn` from `cases.jsonl`.
6. `pascal-anything build /home/beto/Documentos/dev/Repositorios/luni/pascal/luni_core_time_page_clock_pas` && `pascal-anything diff /home/beto/Documentos/dev/Repositorios/luni/pascal/luni_core_time_page_clock_pas`
7. Call it done only when `pascal-anything gate /home/beto/Documentos/dev/Repositorios/luni/pascal/luni_core_time_page_clock_pas` passes.

Do not paste recorded results into source. Do not weaken tests.
