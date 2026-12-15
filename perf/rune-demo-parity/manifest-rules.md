# Rune `demo/` image parity rules

Canonical Rune marketing and golden stills live in `../rune/demo/` (**115** PNGs).

| Prefix | Count | Reference meaning | Luni compare |
|--------|------:|-------------------|--------------|
| `kit/side-*.png` | 12 | Storybook web \| Rune kit-gallery @2x \| diff (see `scripts/text-goldens.py`) | GPU snap same story; metric vs **middle column** |
| `kit/*.png` (other) | 22 | `rune-kit` examples / explorer stills | Mapped in `image-map.json` where Luni has a snap |
| `fx/` | 33 | `examples/lab` GPU effects | **no Luni port** — inventory only |
| `text/` | 21 | Text raster calibration | **no Luni port** — inventory only |
| `opencode/` | 8 | OpenCode UI crops | **no Luni port** — inventory only |
| `motion/`, `light/`, `lab/` | 15 | Motion/light demos | **no Luni port** — inventory only |
| root (`settings-*.png`, etc.) | 4 | `settings` example | **no Luni port** — inventory only |

The kit-gallery gate in `scripts/luni-kit-gallery-compare.py` diffs **Luni vs live Rune** only.

**Primary demo gate (98% dark):** `./scripts/luni-kit-gallery-gate.sh` also runs `luni-rune-demo-parity.py --gate` against `demo/` goldens (`baseline.json`, floor **98%** on mapped dark PNGs).