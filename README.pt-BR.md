# Luni

[English](README.md) · **Português (Brasil)**

Um framework de interface gráfica nativo em Free Pascal completamente baseado em e portado de [`anomalyco/rune`](https://github.com/anomalyco/rune) utilizando [`pascal-anything`](https://github.com/alvesbeto/pascal-anything).

Como o **Luni é uma nova interface gráfica**, ele **não utiliza componentes de interface Lazarus LCL** (`Forms`, `Controls`, `StdCtrls`, `.lfm`). Toda a base compila em Free Pascal puro (`fpc`, `{$mode objfpc}{$H+}`).

## O que já está entregue e verificado

- **Motor de Animação Analítico (`src/motion/`)**: `TSpring` (`duration`, `bounce`), solução analítica fechada (`Under`/`Critical`/`Over`/`Decay`/`Tween`/`Poly`), curvas `TCubicBezier` estilo WebKit, `luni_motion_gesture` (`GestureProject`, `RubberBand`, `VelocityTracker`) e `TAnimationStore` com retargeting contínuo preservando posição e velocidade.
- **Primitivas `luni_core` (`src/core/`)**: `TColorLuni` em linear sRGB, `Oklch`/`Oklcha`, Display P3, parser hex, animação em OKLab pré-multiplicado, tokens de design (`luni_core_tok`) e máquinas de estado com tokens de cerca (`luni_core_machine`).
- **Motor de Layout Retido (`src/taffy/`)**: `TLuniLayoutStore` e `TCompactStyle` com Flexbox (`Row`, `Column`, `Center`, `Gap`, `Padding`, `FlexGrow`, `Absolute` e função de medição folha).
- **Pipeline de Imagens (`src/image/`)**: `ImageRect`, downsampling em luz linear (`DownsampleRgbaLinear`), alocador `TShelves`, `TLuniImageAtlas` endereçado por conteúdo e codecs PNG/JPEG/BMP + saída PNG via FCL.
- **Pipeline de Texto (`src/text/`)**: Quebra de linhas UTF-8 (`MeasureTextLines`), descoberta Fontconfig + rasterização FreeType (`freetypehdyn`) em atlas R8, com fallback determinístico headless.
- **ABI 128B & Rasterizador de Referência CPU (`src/render/`)**: `TLuniInstance` de exatos 128 bytes e `luni_ref` com SDF de retângulo arredondado, bordas, blending, glifos FreeType R8, imagens RGBA e exportação `.png`/`.ppm`.
- **Staging & Renderizador GPU OpenGL 3.3 (`src/gpu/`)**: `PaddedRowBytes`, `NextCapPow2` e `TLuniGlUberRenderer` executando shaders GLSL 330 core instanciados sobre o stream `TLuniInstance` de 128 bytes (retângulos arredondados, sombras Gaussianas analíticas, gradientes verticais, glifos R8 e imagens RGBA8).
- **Janela Nativa X11/GLX sem LCL (`src/platform/`)**: Host X11 + GLX direto sem Lazarus LCL (hover/movimento, clique, roda do mouse `Button4`/`Button5`, teclado `XLookupString`, redimensionamento e fechamento).
- **Edição de Texto, Componentes & CLI (`src/edit/`, `src/kit/`, `src/cli/`)**: `TLuniTextEdit` (cursor/seleção UTF-8 + undo/redo de 128 passos), `luni_kit` (`KitCard`, `KitBadge`, `KitButton`, `KitSwitch`, `KitCheckbox`, `KitSlider`, `KitTabItem`, `KitScrollArea`, `KitTextInput` em `examples/kit_gallery`) e `bin/luni` (`doctor`, `new <dir>`, `version`, `help`).
- **Árvore Declarativa, Runtime e Tooling Headless (`src/runtime/`, `src/tooling/`, `src/luni.pas`)**: builders `LuniEl`/`LuniCol`/`LuniRow`/`LuniText`, `TLuniRuntime` com rolagem `ScrollY` e clipping hierárquico de viewport, hit-testing e execução headless (`--tree`, `--snap`, `--scene`).
- **SDD Completo (`.agents/rules/`)**: Regras, 5 ADRs (`ADR-0001`..`ADR-0005`) e 10 especificações SDD (`00`..`09`) cobrindo todas as 26 crates do Rune, apoiados por 10 pontes `pascal-anything` em `GATE PASS`.

## Compilação e Uso

```bash
./build.sh
./bin/test_luni
./bin/luni doctor
./bin/hello --tree
./bin/kit_gallery --snap gallery.png --scene active
pascal-anything log .
```
