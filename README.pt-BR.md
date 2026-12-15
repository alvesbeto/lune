# Luni

[English](README.md) · **Português (Brasil)**

O **Luni** é um framework de interface gráfica **nativo em Free Pascal** — port integral de [anomalyco/rune](https://github.com/anomalyco/rune) com verificação por [pascal-anything](https://github.com/alvesbeto/pascal-anything). O alvo é **Free Pascal / Lazarus** (`fpc`, `{$mode objfpc}{$H+}`) com **zero LCL no núcleo**: renderização GPU/CPU (OpenGL/Vulkan + `luni_ref`), janelas nativas (X11/Wayland/Win32) e runtime declarativo `TEl` alinhado à árvore de elementos do Rune.

O adaptador opcional [`packages/luni_lcl`](packages/luni_lcl/) permite embutir Luni em apps Lazarus LCL existentes; o framework **não** é construído sobre `Forms`, `Controls` ou `.lfm`.

## Por que o Luni

| | [Rune](https://github.com/anomalyco/rune) | Luni |
|---|---|---|
| Linguagem | Rust / wgpu | Object Pascal (FPC) |
| Verificação | testes Cargo | **`pascal-anything gate`** + `tests/test_luni.lpr` |
| Demos headless | `kit-gallery`, `--snap` | `bin/kit_gallery`, `--scene`, `--snap` |
| Sincronia | — | `PLAN.md` via `pascal-anything analyze` (Rune `@4b25a52b` na última atualização) |

A paridade é **comprovada nas fatias bridgadas**: **32 pontes `GATE PASS`**, **722 casos** de replay, **116** grupos E2E e pisos visuais do kit-gallery em [`perf/kit-gallery-parity/baseline.json`](perf/kit-gallery-parity/baseline.json). O restante do Rune segue **PART** até cada módulo passar pelo loop de port — matriz em [Spec 09](.agents/rules/specs/09-parity-matrix-and-pascal-anything-gates.md).

## Destaques (~61 units em `src/`, ~26k LOC)

- **Núcleo e motion** — cor OKLCH/sRGB, gradientes, `TLiveFloat`, molas, easing, gestos, keyframes, loops.
- **Layout e texto** — flex/grid, cache de medição, BiDi, FreeType + HarfBuzz com fonte variável (`wght`/`opsz`).
- **Render e GPU** — ABI `TLuniInstance` 128 bytes, uber OpenGL 3.3, SPIR-V Vulkan, raster CPU de referência.
- **Runtime** — builders `TEl`, entrada ponteiro/teclado/touch, listas virtuais, clipboard, export a11y.
- **Kit** — 26 componentes `Kit*`; `examples/kit_gallery` com ids de cena iguais ao Rune.
- **Ecossistema** — i18n, edição, spell, FX, Mermaid, notify, knobs, mídia, perf, CLI `bin/luni`.

Últimas fatias de núcleo: **`luni_core_blend_mode`** e **`luni_core_color_matrix`** (`TEl.ColorMatrix`, filtros CSS encadeados e herança `filho.then(ancestral)` em `luni_runtime`). O `luni_ref` compõe camadas `lkLayer` com flags de blend no estilo Rune (`params[0]`).

## Requisitos

- Free Pascal **3.2.2+**
- Linux: libs X11/GLX ou Wayland; `DISPLAY` para snaps GPU headless
- Opcional: [pascal-anything](https://github.com/alvesbeto/pascal-anything) **0.3.27+**

## Compilação e uso

```bash
./build.sh
./bin/test_luni
./bin/luni doctor
./bin/hello --tree
./bin/hello --snap hello.ppm --scene on

./bin/kit_gallery --list-scenes
./bin/kit_gallery --scene ui-switch--basic --size 720x300 --snap switch.ppm --dark --frames 1
# --snap padrão: OpenGL GLX pbuffer; referência CPU: --snap-cpu
```

### Ferramentas de paridade (kit gallery)

```bash
WGPU_BACKEND=gl ../rune/target/release/kit-gallery \
  --scene ui-switch--basic --theme dark --size 720x300 --snap rune.png

python3 scripts/luni-kit-gallery-compare.py --update-baseline   # Luni vs Rune *ao vivo* (15 cenas)
./scripts/luni-kit-gallery-gate.sh
python3 scripts/luni-rune-demo-parity.py --compare  # Luni vs PNGs em ../rune/demo/ (ouro Rune)

pascal-anything log .
pascal-anything analyze ../rune -o PLAN.md
```

## Layout do repositório

| Caminho | Função |
|---------|--------|
| [`src/`](src/) | Framework (núcleo só FCL) |
| [`pascal/`](pascal/) | Pontes `pascal-anything` e `cases.jsonl` |
| [`examples/`](examples/) | `hello`, `kit_gallery` |
| [`packages/luni_lcl/`](packages/luni_lcl/) | Superfície LCL opcional |
| [`.agents/rules/`](.agents/rules/) | Specs SDD, ADRs, matriz de paridade |
| [`luni.lpk`](luni.lpk) | Pacote Lazarus (sem LCL) |

## Contribuir / loop de port

1. `pascal-anything analyze <repo-rune> -o PLAN.md`
2. `pascal-anything bridge …` → implementar `src/port.pas` → `gate` → `enable`
3. Integrar em `src/` e atualizar [Spec 09](.agents/rules/specs/09-parity-matrix-and-pascal-anything-gates.md).

Governança: [AGENTS.md](AGENTS.md) e [`.agents/rules/index.md`](.agents/rules/index.md).

## Traduções

| Idioma | Arquivo |
|--------|---------|
| English (padrão global) | [README.md](README.md) |
| Português (Brasil) | Este arquivo |

Novos idiomas: `README.<locale>.md` + link no cabeçalho dos READMEs.