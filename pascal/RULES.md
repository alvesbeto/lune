# Port rules

Behavior the port must keep exactly, learned from corrections. Every agent prompt pascal-anything writes includes these rules. Edit them by hand, or add one with `pascal-anything rules --add`.

- Luni is a new custom GPU/software-rendered graphical UI framework ported from anomalyco/rune; do NOT use Lazarus LCL UI components (no LCL TForm/TButton/Forms/Controls). Use pure Free Pascal (RTL/FCL) plus direct OS/GPU/software-render units.
- Every Luni unit must preserve Rune's headless verification capability (--snap PNG/PPM, --tree element dump, --script input replay) and deterministic CPU/GPU parity.
