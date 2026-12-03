# Luni

[English](README.md) · **Português (Brasil)**

Um framework de interface gráfica nativo em Free Pascal completamente baseado em e portado de [`anomalyco/rune`](https://github.com/anomalyco/rune) utilizando [`pascal-anything`](https://github.com/alvesbeto/pascal-anything).

Como o **Luni é uma nova interface gráfica**, ele **não utiliza componentes de interface Lazarus LCL** (`Forms`, `Controls`, `StdCtrls`, `.lfm`). Toda a base compila em Free Pascal puro (`fpc`, `{$mode objfpc}{$H+}`).

## O que já está entregue e verificado

- **Motor de Animação Analítico (`src/motion/`)**: `TSpring` (`duration`, `bounce`), solução analítica fechada (`Under`/`Critical`/`Over`/`Decay`/`Tween`/`Poly`), curvas `TCubicBezier` estilo WebKit, `luni_motion_gesture` (`GestureProject`, `RubberBand`, `VelocityTracker`) e `TAnimationStore` com retargeting contínuo preservando posição e velocidade.
- **Primitivas `luni_core` (`src/core/`)**: `TColorLuni` em linear sRGB, `Oklch`/`Oklcha`, Display P3, parser hex, animação em OKLab pré-multiplicado, tokens de design (`luni_core_tok`), máquinas de estado com tokens de cerca (`luni_core_machine`) e formas vetoriais/SVG 2 + triangulação (`luni_core_shape`).
- **Motor de Layout Retido (`src/taffy/`)**: `TLuniLayoutStore` e `TCompactStyle` com Flexbox (`Row`, `Column`, `Center`, `Gap`, `Padding`, `FlexGrow`, `Absolute` e função de medição folha).
- **Pipeline de Imagens (`src/image/`)**: `ImageRect`, downsampling em luz linear (`DownsampleRgbaLinear`), alocador `TShelves`, `TLuniImageAtlas` endereçado por conteúdo e codecs PNG/JPEG/BMP + saída PNG via FCL.
- **Pipeline de Texto (`src/text/`)**: Quebra de linhas UTF-8 (`MeasureTextLines`), descoberta Fontconfig + rasterização FreeType (`freetypehdyn`) em atlas R8, com fallback determinístico headless.
- **ABI 128B & Rasterizador de Referência CPU (`src/render/`)**: `TLuniInstance` de exatos 128 bytes e `luni_ref` com SDF de retângulo arredondado, bordas/bordas tracejadas, sombras externas e inset, gradientes verticais/radiais/angulares, segmentos e triângulos vetoriais AA, glifos FreeType R8, imagens RGBA e exportação `.png`/`.ppm`.
- **Staging & Renderizador GPU OpenGL 3.3 (`src/gpu/`)**: `PaddedRowBytes`, `NextCapPow2` e `TLuniGlUberRenderer` executando shaders GLSL 330 core instanciados sobre o stream `TLuniInstance` de 128 bytes (10 kinds de instância ativos).
- **Janela Nativa X11/GLX & Clipboard sem LCL (`src/platform/`)**: Host X11 + GLX direto sem Lazarus LCL (hover/movimento, cliques esquerdo/meio/direito, roda do mouse `Button4`/`Button5`, teclado UTF-8 via XIM `Xutf8LookupString`, `XdndAware`, redimensionamento, fechamento e `luni_clipboard` com modo em memória + seleção X11 `CLIPBOARD`/`PRIMARY`).
- **Edição de Texto, Componentes & CLI (`src/edit/`, `src/kit/`, `src/cli/`)**: `TLuniTextEdit` (cursor/seleção UTF-8 + `Ctrl+A/C/X/V/Z` + undo/redo de 128 passos), `luni_kit` (`KitCard`, `KitBadge`, `KitButton`, `KitSwitch`, `KitCheckbox`, `KitSlider`, `KitTabItem`, `KitScrollArea`, `KitProgress`, `KitDivider`, `KitRadioItem`, `KitTextInput` em `examples/kit_gallery`) e `bin/luni` (`doctor`, `new <dir>` gerando `.lpr` + `build.sh` + `.lpi` Lazarus, `version`, `help`).
- **Integração Lazarus & Pascal Puro (`luni.lpk`, `packages/luni_lcl/`)**: Pacote `luni.lpk` somente FCL (zero LCL) utilizável diretamente no Lazarus IDE ou via FPC puro, além de adaptador opcional `packages/luni_lcl/luni_lcl.lpk` (`TLuniLCLSurface`) fora de `src/`.
- **Árvore Declarativa, Runtime e Tooling Headless (`src/runtime/`, `src/tooling/`, `src/luni.pas`)**: builders `LuniEl`/`LuniCol`/`LuniRow`/`LuniText`/`LuniPixels`/`LuniCanvas`, `TLuniRuntime` com `TLuniTx`/`TLuniDrag`/`TLuniPointerEvent`, eventos ricos (`OnPressTx`, `OnDoublePress`, `OnSecondaryPress`, `OnMiddlePress`, `OnDrag` + `Escape`, `OnHoverChange`, `OnPointerMove`, `OnAnyPress`, `OnFocusChange`, `OnScrollOffset`, `OnPaste`), rolagem `ScrollY` + clipping hierárquico e execução headless (`--tree`, `--snap`, `--scene`).
- **SDD Completo (`.agents/rules/`)**: Regras, 5 ADRs (`ADR-0001`..`ADR-0005`) e 10 especificações SDD (`00`..`09`) com comparação honesta de todas as 26 crates do Rune, apoiadas por 11 pontes `pascal-anything` em `GATE PASS`.

## Compilação e Uso

```bash
./build.sh
./bin/test_luni
./bin/luni doctor
./bin/hello --tree
./bin/kit_gallery --snap gallery.png --scene active
pascal-anything log .
```
