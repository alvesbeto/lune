---
description: Luni no Lazarus — componentes, formulários .lunefm, paletas, paridade LCL, instalador multi-OS, projetos Luni vs LCL, responsividade e roadmap mobile.
alwaysApply: false
---

# Spec 11: Componentes Lazarus, formulários Luni e instalador

## Escopo

Transformar o Luni em **alternativa ao LCL** dentro do ecossistema Lazarus (comparável a **FMX vs VCL** no Delphi), sem contaminar o **runtime** do executável com LCL.

| Camada | Pasta / artefato | LCL no .exe? |
| --- | --- | --- |
| Motor Rune | `src/`, `lunilib.lpk` | Não |
| Componentes runtime | `packages/luni_components/` | Não |
| Design-time IDE | `packages/luni_design/` | Não (só no `lazarus` IDE) |
| Ponte legada | `packages/luni_lcl/` | Sim (apenas apps híbridos legados) |

## Inspiração FMX (Delphi)

- Escolha de **tipo de projeto** na criação (LCL vs Luni).
- Formulário com **propriedades publicadas** e **eventos** nomeados como no LCL quando semanticamente iguais.
- Layout **responsivo** (anchors, align, margins, flex) via `luni_taffy`, não posição fixa como default.
- **Multiplataforma**: desktop primeiro; mobile em fase separada com os mesmos componentes de alto nível.

## Formato `.lunefm`

Texto UTF-8, uma árvore de objetos (estilo `.lfm` / `.fmx`):

```text
object MainForm: TLuniForm
  Left = 0
  Top = 0
  Width = 480
  Height = 320
  Caption = 'Hello'
  LayoutKind = lkFlexColumn
  OnShow = MainFormShow
  object BtnOk: TLuniButton
    Caption = 'OK'
    OnClick = BtnOkClick
  end
end
```

- **Não-visuais** (`TLuniTimer`, `TLuniDataModule`, actions) no mesmo arquivo ou em `.lunefm` de datamodule, como no LCL.
- Loader runtime: unit `luni_fm_reader.pas` (fase P2); até lá, generator mínimo a partir do designer.

## Hierarquia de componentes (MVP → completo)

| Classe | Herda de | Paleta (categoria) | Fase |
| --- | --- | --- | --- |
| `TLuniComponent` | `TComponent` | — | P1 |
| `TLuniControl` | `TLuniComponent` | — | P1 |
| `TLuniForm` | `TLuniControl` | Luni Standard | P1 |
| `TLuniPanel` | `TLuniControl` | Luni Containers | P1 |
| `TLuniButton` | `TLuniControl` | Luni Standard | P1 |
| `TLuniLabel` | `TLuniControl` | Luni Standard | P2 |
| `TLuniEdit` | `TLuniControl` | Luni Standard | P2 |
| `TLuniScrollBox` | `TLuniControl` | Luni Containers | P3 |
| … `luni_kit` | `TLuniControl` | Luni Advanced | P4+ |

Cada classe publica **propriedades** e **eventos**; a matriz de paridade com LCL vive em `docs/lcl-luni-property-parity.md` (gerada/atualizada junto com o componente).

## Paridade LCL (regra)

Para cada propriedade/evento LCL mapeável:

1. Mesmo **nome publicado** quando o comportamento for equivalente.
2. Se diferente, **prefixo ou sufixo documentado** + entrada na matriz + ADR se quebrar compatibilidade.
3. Eventos usam **mesmo tipo de método** (`TNotifyEvent`, `TMouseEvent`, etc.) quando couber no RTL/FCL; senão tipo Luni dedicado com nome claro.

**Obrigatório**: todo componente visual tem ao menos `OnClick` ou evento dominante do controle; formulário tem `OnShow`, `OnClose`, `OnResize`.

## Designer (design-time)

- Pacote `luni_design.lpk`: registro na paleta, **Property Editor** onde necessário, ícones por categoria.
- Superfície de design: plugin IDE que usa **coordenadas Luni** e grid; redimensionamento por handles (8 pontos), snap, ordem Z.
- Componentes **arrastáveis** da paleta para o formulário ativo `TLuniForm`.
- Sincronização bidirecional `.lunefm` ↔ código Pascal (fields `published`).

## Novo projeto no Lazarus

Templates em `packages/ide/project_templates/`:

| Template | Saída | Usa LCL no app? |
| --- | --- | --- |
| **LCL Application** | `.lpr` + `.lfm` (padrão Lazarus) | Sim |
| **Luni Application** | `.lpr` + `.lunefm` + `uses luni, luni_form` | Não |
| **Luni + Data Module** | + `*.lunefm` datamodule | Não |

Wizard exposto via `IDEFPDocNode` / pacote `luni_ide_package` (fase P2).

## Compilação e executável “limpo”

- App Luni: `-Fu` para `lunilib.lpk` + `luni_components`; **sem** `-dLCL`.
- Link final: apenas RTL/FCL + backends nativos (`platform/`, `gpu/`).
- Sem units órfãs: `luni_embedded_manifest.pas` lista units permitidas no link (fase P3).
- Release: `-O2`, strip símbolos debug fora de builds dev (documentado no README do template).

## Instalador (`installer/`)

Requisitos:

| SO | Detecção de instalações Lazarus |
| --- | --- |
| **Linux** | `~/.lazarus`, `/usr/share/lazarus`, `/usr/local/share/lazarus`, caminhos fpCDS/fpcupdeluxe em `~/.config` |
| **Windows** | Registro `Lazarus`, `Program Files\Lazarus`, instalações portáteis |
| **macOS** | `Applications/Lazarus.app`, `~/Applications/Lazarus.app` |

Fluxo:

1. Listar instalações encontradas; usuário escolhe uma.
2. Verificar versão mínima Lazarus/FPC (documentada no instalador).
3. `lazbuild lunilib.lpk`, `luni_components.lpk`, `luni_design.lpk` para o target CPU/OS.
4. Copiar templates IDE e registrar em `idemacro` / `packagefiles.xml` conforme API Lazarus.
5. **Rebuild do Lazarus** (`make bigide` ou equivalente) com confirmação do usuário (como TMS/MSE installers).
6. Log em arquivo e resumo na tela.

Scripts iniciais: `installer/luni-setup` (POSIX), `installer/luni-setup.exe` (fase P3, empacotado).

## Responsividade

- Propriedades de layout: `Align`, `Anchors` (subconjunto LCL), `FlexGrow`, `FlexShrink`, `Margin`, `Padding` mapeadas para `luni_taffy`.
- Formulário redimensionável propaga medida via `TLuniRuntime` (`Measure` → `Apply`).
- Breakpoints (opcional P4): widths nomeados estilo FMX `StyleBook`.

## Plataformas (roadmap)

| Fase | Alvos | Notas |
| --- | --- | --- |
| **P0** | SDD + skeleton pacotes + instalador spec | Este commit |
| **P1** | Desktop Linux (X11/Wayland) designer + 3 controles | MVP |
| **P2** | Windows, macOS, wizard projeto | |
| **P3** | Instalador GUI + rebuild IDE estável | |
| **P4** | Paleta ampla `luni_kit` + paridade matriz ≥80% Standard | |
| **M1** | Android (telefone/tablet/TV) | toolchain FPC/Lazarus mobile quando disponível |
| **M2** | iOS | mesmo stack |

## Sincronização SDD (obrigatória ao mudar componentes)

Sempre que alterar um componente Luni no Lazarus, **na mesma entrega**:

1. Atualizar **Spec 11** ou subseção do componente.
2. Atualizar `docs/lcl-luni-property-parity.md` (linha do componente).
3. Regenerar ou ajustar **`.lpk`** (`luni_components`, `luni_design` se propriedade design-time).
4. Atualizar **registro** `luni_reg.pas` / `luni_design_reg.pas` (paleta e categorias).
5. Atualizar **template** de projeto se o `.lunefm` default mudar.
6. Atualizar script **`installer/`** se paths ou pacotes mudarem.
7. Rodar `./build.sh` + `lazbuild packages/luni_components/luni_components.lpk` (quando `lazbuild` presente).
8. Entrada em `CHANGELOG.md` e, se comportamento público, `specs/09-parity-matrix`.

## Pontes `pascal-anything`

Lógica de layout/controle em `src/kit` e `src/runtime` continua com gates; wrappers `TLuni*` delegam para `TEl`/`luni_kit` sem duplicar semântica.

## Pendências imediatas

- [x] P1: `luni_form_runtime.pas` + `RunLuniForm` (loop nativo `LuniRun`).
- [x] P1: editor IDE “Snap to 8px grid” em `luni_control_editor.pas`.
- [x] P2: `luni_fm_stream.pas` leitor/gravador `.lunefm`.
- [x] P2: canvas de design (`luni_design_canvas.pas`) com arrastar/redimensionar (8 handles, grid 8px).
- [x] P2: wizard **Luni Application** (`luni_ide_wizard.pas`) + template `project1.lpi`.
- [x] P2: `TLuniLabel`, `TLuniEdit` na paleta + runtime básico.
- [x] P2: instalador `installer/luni-setup` (+ stub `luni-setup.ps1`).
- [x] P2: matriz paridade atualizada (Form, Panel, Button, Label, Edit).
- [ ] P3: CI `lazbuild` nos três SO (quando runner tiver Lazarus).
- [ ] P3: instalador GUI empacotado + rebuild IDE automatizado.