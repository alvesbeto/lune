program kit_gallery;

{$mode objfpc}{$H+}

{ Luni kit-gallery — browse every `luni_kit` widget and headline runtime slices
  (virtual_rows, live toast, knobs, modal dialog). Layout mirrors Rune
  `examples/kit-gallery` explorer sections; headless: `--scene`, `--snap`, `--tree`. }

uses
  SysUtils, Math, luni, luni_core_tok, luni_core_live, luni_edit, luni_highlights,
  luni_knobs, luni_kit;

const
  GALLERY_W = 720.0;
  GALLERY_H = 560.0;
  STORY_VIEW_W = 720.0;
  STORY_VIEW_H = 480.0;
  STORY_PAD = 24.0;
  SEC_INDEX = 0;
  SEC_CONTROLS = 1;
  SEC_INPUTS = 2;
  SEC_DISPLAY = 3;
  SEC_DATA = 4;
  SEC_VIZ = 5;
  SEC_SYSTEM = 6;

type
  PGalleryState = ^TGalleryState;
  TGalleryState = record
    Dark: Boolean;
    Count: Integer;
    Section: Integer;
    SwitchOn: Boolean;
    Agreed: Boolean;
    Progress: Single;
    RadioIdx: Integer;
    SegDemoIdx: Integer;
    AccordionOpen: Boolean;
    AccPick: string;
    SelectOpen: Boolean;
    DialogOpen: Boolean;
    ToastOn: Boolean;
    TreeExpanded: Boolean;
    TreeSelected: Integer;
    Input: TLuniTextEdit;
    Knobs: TKnobRegistry;
    ToastOpacity: TLiveFloat;
    ToastOffsetY: TLiveFloat;
    VirtualKeys: TStringArray;
    VirtualVersion: QWord;
    { Empty = explorer shell. 'index' = rune index frame. Else = Storybook story id. }
    IsolatedStory: string;
  end;

const
  PARITY_STORY_IDS: array[0..21] of string = (
    'index',
    'explorer',
    'ui-button--playground',
    'ui-button--variants',
    'ui-button--all-states',
    'ui-switch--basic',
    'ui-checkbox--basic',
    'ui-slider--basic',
    'components-progress--basic',
    'ui-segmented-control--basic',
    'ui-accordion--basic',
    'ui-badge--basic',
    'ui-text-input--playground',
    'ui-text-input--states',
    'ui-select--playground',
    'ui-select--grouped',
    'ui-menu--rich',
    'components-card--warning',
    'ui-dialog--basic',
    'ui-toast--all-examples',
    'rune-markdown--basic',
    'rune-diff--custom'
  );

procedure OnIncrement(StatePtr: Pointer);
begin
  Inc(PGalleryState(StatePtr)^.Count);
end;

procedure OnToggleTheme(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  S^.Dark := not S^.Dark;
end;

procedure OnToggleSwitch(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  S^.SwitchOn := not S^.SwitchOn;
end;

procedure OnToggleAgreed(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  S^.Agreed := not S^.Agreed;
end;

procedure OnSliderDec(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  S^.Progress := Max(0.0, S^.Progress - 0.1);
end;

procedure OnSliderInc(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  S^.Progress := Min(1.0, S^.Progress + 0.1);
end;

procedure OnInputKey(StatePtr: Pointer; const Ev: TLuniKeyEvent);
begin
  ApplyKeyToTextEdit(PGalleryState(StatePtr)^.Input, Ev);
end;

procedure OnSecIndex(StatePtr: Pointer); begin PGalleryState(StatePtr)^.Section := SEC_INDEX; end;
procedure OnSecControls(StatePtr: Pointer); begin PGalleryState(StatePtr)^.Section := SEC_CONTROLS; end;
procedure OnSecInputs(StatePtr: Pointer); begin PGalleryState(StatePtr)^.Section := SEC_INPUTS; end;
procedure OnSecDisplay(StatePtr: Pointer); begin PGalleryState(StatePtr)^.Section := SEC_DISPLAY; end;
procedure OnSecData(StatePtr: Pointer); begin PGalleryState(StatePtr)^.Section := SEC_DATA; end;
procedure OnSecViz(StatePtr: Pointer); begin PGalleryState(StatePtr)^.Section := SEC_VIZ; end;
procedure OnSecSystem(StatePtr: Pointer); begin PGalleryState(StatePtr)^.Section := SEC_SYSTEM; end;

procedure OnAppearanceDark(StatePtr: Pointer); begin PGalleryState(StatePtr)^.Dark := True; end;
procedure OnAppearanceLight(StatePtr: Pointer); begin PGalleryState(StatePtr)^.Dark := False; end;

procedure OnRadio0(StatePtr: Pointer); begin PGalleryState(StatePtr)^.RadioIdx := 0; end;
procedure OnRadio1(StatePtr: Pointer); begin PGalleryState(StatePtr)^.RadioIdx := 1; end;
procedure OnRadio2(StatePtr: Pointer); begin PGalleryState(StatePtr)^.RadioIdx := 2; end;

procedure OnSegDemo0(StatePtr: Pointer); begin PGalleryState(StatePtr)^.SegDemoIdx := 0; end;
procedure OnSegDemo1(StatePtr: Pointer); begin PGalleryState(StatePtr)^.SegDemoIdx := 1; end;
procedure OnSegDemo2(StatePtr: Pointer); begin PGalleryState(StatePtr)^.SegDemoIdx := 2; end;
procedure OnSegPick3(StatePtr: Pointer); begin PGalleryState(StatePtr)^.SegDemoIdx := 3; end;

procedure OnSegPick0(StatePtr: Pointer); begin PGalleryState(StatePtr)^.SegDemoIdx := 0; end;
procedure OnSegPick1(StatePtr: Pointer); begin PGalleryState(StatePtr)^.SegDemoIdx := 1; end;
procedure OnSegPick2(StatePtr: Pointer); begin PGalleryState(StatePtr)^.SegDemoIdx := 2; end;

procedure OnAccordionToggle(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  S^.AccordionOpen := not S^.AccordionOpen;
end;

procedure OnAccToggleFirst(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  if S^.AccPick = 'first' then
    S^.AccPick := ''
  else
    S^.AccPick := 'first';
end;

procedure OnAccToggleSecond(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  if S^.AccPick = 'second' then
    S^.AccPick := ''
  else
    S^.AccPick := 'second';
end;

procedure OnSelectToggle(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  S^.SelectOpen := not S^.SelectOpen;
end;

procedure OnOpenDialog(StatePtr: Pointer); begin PGalleryState(StatePtr)^.DialogOpen := True; end;
procedure OnCloseDialog(StatePtr: Pointer); begin PGalleryState(StatePtr)^.DialogOpen := False; end;

procedure OnDialogConfirm(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  Inc(S^.Count);
  S^.DialogOpen := False;
end;

procedure OnDialogEscape(StatePtr: Pointer; var Tx: TLuniTx);
begin
  PGalleryState(StatePtr)^.DialogOpen := False;
end;

procedure OnSelectOption(StatePtr: Pointer);
begin
  PGalleryState(StatePtr)^.SelectOpen := False;
end;

procedure OnToggleToast(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  S^.ToastOn := not S^.ToastOn;
  if S^.ToastOn then
  begin
  LiveFloatSet(S^.ToastOpacity, 1.0);
  LiveFloatSet(S^.ToastOffsetY, 0.0);
  end;
end;

procedure OnTreeToggle(StatePtr: Pointer);
var
  S: PGalleryState;
begin
  S := StatePtr;
  S^.TreeExpanded := not S^.TreeExpanded;
end;

procedure OnTreeSelectFolder(StatePtr: Pointer); begin PGalleryState(StatePtr)^.TreeSelected := 0; end;
procedure OnTreeSelectFile(StatePtr: Pointer); begin PGalleryState(StatePtr)^.TreeSelected := 1; end;

function GalleryFeedKey(S: Pointer; I: Integer): string;
begin
  Result := PGalleryState(S)^.VirtualKeys[I];
end;

function GalleryFeedRow(S: Pointer; I: Integer): TEl;
var
  St: PGalleryState;
  T: TLuniTokTheme;
begin
  St := S;
  T := TokTheme(St^.Dark);
  Result := LuniRow
    .Key(GalleryFeedKey(S, I))
    .WFull
    .H(34.0)
    .Padding(8.0)
    .Radius(RADIUS_SM)
    .Fill(T.ControlTrack)
    .Border(1.0, T.CardBorder)
    .JustifyBetween
    .Center
    .Child(LuniText(GalleryFeedKey(S, I)).Font(TypeBody).Color(T.Text))
    .Child(KitBadge('#' + IntToStr(I mod 8), I, St^.Dark));
end;

function GalleryCaption(const Id, Title: string; Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
begin
  T := TokTheme(Dark);
  Result := LuniCol.Gap(4.0).WFull
    .Child(LuniText(Id).Font(TypeLabel).Color(T.TextSecondary))
    .Child(LuniText(Title).Font(TypeBody).Color(T.Text));
end;

function BuildSectionIndex(S: PGalleryState): TEl;
const
  ITEMS: array[0..6] of string = (
    'Index — catalog of ported kit widgets',
    'Controls — buttons, switch, checkbox, radio, slider, progress',
    'Inputs — text field, select, segmented control',
    'Display — badges, accordion, divider, tooltip',
    'Data — table, tree, virtualized feed (virtual_rows)',
    'Viz — code, markdown, mermaid, chart, split diff',
    'System — knobs panel, toast, modal dialog'
  );
var
  I: Integer;
  Panel: TEl;
  T: TLuniTokTheme;
begin
  T := TokTheme(S^.Dark);
  Panel := KitScrollArea('scroll_index', GALLERY_W - 80.0, 380.0, S^.Dark);
  for I := 0 to High(ITEMS) do
    Panel.Child(
      LuniRow.WFull.Padding(10.0).Radius(RADIUS_MD).Fill(T.ControlTrack)
        .Border(1.0, T.CardBorder).Gap(10.0).ItemsCenter
        .Child(KitBadge(IntToStr(I), I, S^.Dark))
        .Child(LuniText(ITEMS[I]).Font(TypeBody).Color(T.Text).Wrap)
    );
  Result := Panel;
end;

function BuildSectionControls(S: PGalleryState): TEl;
begin
  Result := KitScrollArea('scroll_controls', GALLERY_W - 80.0, 380.0, S^.Dark).Gap(12.0)
    .Child(GalleryCaption('ui-button', 'KitButton variants', S^.Dark))
    .Child(LuniRow.Gap(8.0).Wrap
      .Child(KitButton('btn_pri', 'Primary', kvPrimary, S^.Dark, @OnIncrement))
      .Child(KitButton('btn_sec', 'Secondary', kvSecondary, S^.Dark, @OnToggleTheme))
      .Child(KitButton('btn_ghost', 'Ghost', kvGhost, S^.Dark, @OnIncrement)))
    .Child(GalleryCaption('ui-switch', 'KitSwitch / KitCheckbox', S^.Dark))
    .Child(LuniRow.Gap(14.0).Wrap.Center
      .Child(KitSwitch('sw', 'Notify', S^.SwitchOn, S^.Dark, @OnToggleSwitch))
      .Child(KitCheckbox('chk', 'Ready', S^.Agreed, S^.Dark, @OnToggleAgreed)))
    .Child(GalleryCaption('ui-radio', 'KitRadioItem group', S^.Dark))
    .Child(LuniRow.Gap(12.0).Wrap
      .Child(KitRadioItem('rad0', 'Alpha', S^.RadioIdx = 0, S^.Dark, @OnRadio0))
      .Child(KitRadioItem('rad1', 'Beta', S^.RadioIdx = 1, S^.Dark, @OnRadio1))
      .Child(KitRadioItem('rad2', 'Gamma', S^.RadioIdx = 2, S^.Dark, @OnRadio2)))
    .Child(GalleryCaption('ui-slider', 'KitSlider + KitProgress', S^.Dark))
    .Child(KitSlider('sld', S^.Progress, 280.0, S^.Dark, @OnSliderDec, @OnSliderInc))
    .Child(KitProgress(S^.Progress, 280.0, S^.Dark))
    .Child(GalleryCaption('ui-segmented', 'KitSegmented (demo)', S^.Dark))
    .Child(KitSegmented('seg_demo', ['One', 'Two', 'Three'], S^.SegDemoIdx, S^.Dark,
      [@OnSegDemo0, @OnSegDemo1, @OnSegDemo2]));
end;

function BuildSectionInputs(S: PGalleryState): TEl;
begin
  Result := KitScrollArea('scroll_inputs', GALLERY_W - 80.0, 380.0, S^.Dark).Gap(12.0)
    .Child(GalleryCaption('ui-text-input', 'KitTextInput + TLuniTextEdit', S^.Dark))
    .Child(KitTextInput('input', 'Type here…', @S^.Input, False, S^.Dark, @OnInputKey))
    .Child(GalleryCaption('ui-select', 'KitSelect', S^.Dark))
    .Child(KitSelect('select', 'Choose framework', S^.SelectOpen, S^.Dark, @OnSelectToggle,
      ['Luni', 'Rune parity', 'Free Pascal'],
      [@OnSelectOption, @OnSelectOption, @OnSelectOption]))
    .Child(LuniText('Focus the field; keyboard routes through runtime Tx/FIFO like Rune.')
      .Font(TypeLabel).Color(TokTheme(S^.Dark).TextSecondary).Wrap);
end;

function BuildSectionDisplay(S: PGalleryState): TEl;
var
  AccBody: TEl;
begin
  AccBody := LuniText('Accordion body — same pattern as Rune display stories.')
    .Font(TypeBody).Color(TokTheme(S^.Dark).Text).Wrap;
  Result := KitScrollArea('scroll_display', GALLERY_W - 80.0, 380.0, S^.Dark).Gap(12.0)
    .Child(GalleryCaption('ui-badge', 'KitBadge accents', S^.Dark))
    .Child(LuniRow.Gap(6.0).Wrap
      .Child(KitBadge('Info', 0, S^.Dark))
      .Child(KitBadge('OK', 1, S^.Dark))
      .Child(KitBadge('Warn', 2, S^.Dark)))
    .Child(KitDivider(S^.Dark))
    .Child(KitAccordion('acc', 'Details', S^.AccordionOpen, S^.Dark, @OnAccordionToggle, AccBody))
    .Child(GalleryCaption('ui-tooltip', 'KitTooltip', S^.Dark))
    .Child(KitTooltip('Parity with Rune hover hints', S^.Dark));
end;

function BuildSectionData(S: PGalleryState): TEl;
var
  Rows: array[0..2] of TStringArray;
  VirtualList: TEl;
begin
  SetLength(Rows[0], 3);
  Rows[0][0] := 'Luni';
  Rows[0][1] := 'headless';
  Rows[0][2] := 'OK';
  SetLength(Rows[1], 3);
  Rows[1][0] := 'virtual_rows';
  Rows[1][1] := 'window';
  Rows[1][2] := 'MVP';
  SetLength(Rows[2], 3);
  Rows[2][0] := 'pascal-anything';
  Rows[2][1] := 'gate';
  Rows[2][2] := 'PASS';

  VirtualList := LuniCol.Key('virtual_feed').WFull.FlexCol.Gap(4.0)
    .VirtualRows(Length(S^.VirtualKeys), 34.0, @GalleryFeedKey, @GalleryFeedRow)
    .VirtualRowsVersion(S^.VirtualVersion);

  Result := KitScrollArea('scroll_data', GALLERY_W - 80.0, 380.0, S^.Dark).Gap(12.0)
    .Child(GalleryCaption('rune-table', 'KitTable', S^.Dark))
    .Child(KitTable('tbl', ['Component', 'Mode', 'Status'], Rows, S^.Dark))
    .Child(GalleryCaption('rune-tree', 'KitTreeRow', S^.Dark))
    .Child(LuniCol.Gap(2.0).WFull
      .Child(KitTreeRow('tree_root', 'src', 0, True, S^.TreeExpanded, S^.TreeSelected = 0,
        S^.Dark, @OnTreeToggle, @OnTreeSelectFolder))
      .Child(KitTreeRow('tree_child', 'kit_gallery.lpr', 1, False, False,
        S^.TreeSelected = 1, S^.Dark, @OnTreeToggle, @OnTreeSelectFile)))
    .Child(GalleryCaption('rune-index', 'Virtualized feed (El::virtual_rows)', S^.Dark))
    .Child(LuniEl.Key('feed_scroll').WFull.H(180.0).Grow.ScrollY.Child(VirtualList));
end;

function BuildSectionViz(S: PGalleryState): TEl;
const
  LEFT: array[0..2] of string = (' fn old()', '   exit;', ' end;');
  RIGHT: array[0..2] of string = (' fn new()', '   Result := 0;', ' end;');
var
  Md: string;
begin
  Md := '## Luni Kit' + LineEnding +
    'Headless **Free Pascal** port of [Rune](https://github.com/anomalyco/rune).' + LineEnding +
    LineEnding +
    '- `KitCodeView` + highlights' + LineEnding +
    '- `KitMermaidView`' + LineEnding +
    '- `KitSplitDiff`';
  Result := KitScrollArea('scroll_viz', GALLERY_W - 80.0, 380.0, S^.Dark).Gap(10.0)
    .Child(KitCodeView('code', 'procedure Frame(Dt: Double);', hlPascal, S^.Dark))
    .Child(KitMarkdownView('md', Md, S^.Dark))
    .Child(KitMermaidView('mm', 'flowchart LR' + LineEnding + '  A[Rune] --> B[Luni]', 340.0, 72.0,
      S^.Dark))
    .Child(KitBarChart('chart', [18.0, 42.0, 31.0, 24.0], ['gates', 'cases', 'E2E', 'kit'], 340.0,
      96.0, S^.Dark))
    .Child(KitSplitDiff('diff', LEFT, RIGHT, S^.Dark));
end;

function BuildSectionSystem(S: PGalleryState): TEl;
begin
  Result := KitScrollArea('scroll_system', GALLERY_W - 80.0, 380.0, S^.Dark).Gap(12.0)
    .Child(GalleryCaption('rune-knobs', 'KitKnobsPanel + TKnobRegistry', S^.Dark))
    .Child(KitKnobsPanel('knobs', S^.Knobs, S^.Dark))
    .Child(GalleryCaption('ui-toast', 'KitToast with LiveFloat', S^.Dark))
    .Child(LuniRow.Gap(8.0)
      .Child(KitButton('btn_toast', 'Toggle toast', kvSecondary, S^.Dark, @OnToggleToast))
      .Child(LuniText('Uses runtime LiveOpacity / LiveOffsetY stepping.').Font(TypeLabel)
        .Color(TokTheme(S^.Dark).TextSecondary)))
    .Child(GalleryCaption('ui-dialog', 'KitDialog modal', S^.Dark))
    .Child(KitButton('btn_dlg', 'Open dialog', kvPrimary, S^.Dark, @OnOpenDialog));
end;

function BuildSectionBody(S: PGalleryState): TEl;
begin
  case S^.Section of
    SEC_INDEX: Result := BuildSectionIndex(S);
    SEC_CONTROLS: Result := BuildSectionControls(S);
    SEC_INPUTS: Result := BuildSectionInputs(S);
    SEC_DISPLAY: Result := BuildSectionDisplay(S);
    SEC_DATA: Result := BuildSectionData(S);
    SEC_VIZ: Result := BuildSectionViz(S);
    SEC_SYSTEM: Result := BuildSectionSystem(S);
  else
    Result := BuildSectionIndex(S);
  end;
end;

function StoryPinFrame(S: PGalleryState; Body: TEl): TEl;
begin
  Result := LuniCol.Key('frame').WFull.HFull.Fill(TokTheme(S^.Dark).Bg).Padding(STORY_PAD).Child(Body);
end;

function StoryTextField(const KeyStr, Placeholder, Value: string; Disabled, Invalid: Boolean;
  Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
  BorderC, TextC: TColorLuni;
  DisplayStr: string;
  Row: TEl;
begin
  T := TokTheme(Dark);
  if Invalid then BorderC := TokAccent(3, Dark) else BorderC := T.CardBorder;
  if Value <> '' then
  begin
    DisplayStr := Value;
    TextC := T.Text;
  end
  else
  begin
    DisplayStr := Placeholder;
    TextC := T.TextSecondary;
  end;
  if Disabled then
    Row := LuniRow
      .Key(KeyStr)
      .Size(280.0, 34.0)
      .Padding(8.0)
      .Radius(RADIUS_MD)
      .Fill(T.ControlTrack)
      .Border(1.5, BorderC)
      .Disabled.Inert
  else
    Row := LuniRow
      .Key(KeyStr)
      .Size(280.0, 34.0)
      .Padding(8.0)
      .Radius(RADIUS_MD)
      .Fill(T.ControlTrack)
      .Border(1.5, BorderC);
  Result := Row.Child(LuniText(DisplayStr).Font(TypeBody).Color(TextC));
end;

function StoryWarningCard(Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
  Acc: TColorLuni;
begin
  T := TokTheme(Dark);
  Acc := TokAccent(2, Dark);
  Result := KitCard(Dark, 'card')
    .Child(
      LuniRow.WFull.Gap(10.0).ItemsStart
        .Child(LuniEl.Size(4.0, 52.0).Radius(2.0).Fill(Acc))
        .Child(
          LuniCol.Gap(6.0).Grow
            .Child(LuniText('Card title').Font(TypeTitle).Color(T.Text))
            .Child(LuniText('Small supporting text.').Font(TypeBody).Color(T.TextSecondary).Wrap)
            .Child(KitButton('card_act', 'Action', kvNeutral, Dark, @OnIncrement))
        )
    );
end;

function RenderIsolatedStoryBody(S: PGalleryState): TEl;
const
  LEFT: array[0..2] of string = (' fn old()', '   exit;', ' end;');
  RIGHT: array[0..2] of string = (' fn new()', '   Result := 0;', ' end;');
  SEG4: array[0..3] of string = ('Label', 'Label', 'Label', 'Label');
var
  Md: string;
  AccBody, AccBody2: TEl;
  AccItems: array[0..1] of TKitAccordionItem;
begin
  case S^.IsolatedStory of
    'index':
      Result := BuildSectionIndex(S);
    'ui-button--playground':
      Result := LuniRow.Child(KitButton('btn', 'Button', kvNeutral, S^.Dark, @OnIncrement));
    'ui-button--variants':
      Result := LuniRow.Gap(12.0).Wrap
        .Child(KitButton('n', 'Neutral', kvNeutral, S^.Dark, @OnIncrement))
        .Child(KitButton('s', 'Secondary', kvSecondary, S^.Dark, @OnIncrement))
        .Child(KitButton('p', 'Submit', kvPrimary, S^.Dark, @OnIncrement))
        .Child(KitButton('g', 'Ghost', kvGhost, S^.Dark, @OnIncrement));
    'ui-button--all-states':
      Result := LuniCol.Gap(12.0).ItemsStart
        .Child(KitButton('neutral', 'Neutral', kvNeutral, S^.Dark, @OnIncrement))
        .Child(KitButton('secondary', 'Secondary', kvSecondary, S^.Dark, @OnIncrement))
        .Child(KitButton('primary', 'Submit', kvPrimary, S^.Dark, @OnIncrement))
        .Child(KitButton('ghost', 'Ghost', kvGhost, S^.Dark, @OnIncrement));
    'components-card--warning':
      Result := StoryWarningCard(S^.Dark);
    'ui-switch--basic':
      Result := KitSwitch('sw', 'Enable notifications', S^.SwitchOn, S^.Dark, @OnToggleSwitch);
    'ui-checkbox--basic':
      Result := KitCheckbox('cb', 'Checkbox', S^.Agreed, S^.Dark, @OnToggleAgreed);
    'ui-slider--basic':
      Result := KitSlider('sld', S^.Progress, 280.0, S^.Dark, @OnSliderDec, @OnSliderInc);
    'components-progress--basic':
      Result := KitProgressLabeled(S^.Progress, S^.Dark, 'Progress', True);
    'ui-segmented-control--basic':
      Result := KitSegmented('seg', SEG4, S^.SegDemoIdx, S^.Dark,
        [@OnSegPick0, @OnSegPick1, @OnSegPick2, @OnSegPick3]);
    'ui-accordion--basic':
      begin
        AccBody := LuniText('Accordion content.')
          .Font(TypeBody).Color(TokTheme(S^.Dark).TextSecondary);
        AccBody2 := LuniText('More content.')
          .Font(TypeBody).Color(TokTheme(S^.Dark).TextSecondary);
        AccItems[0].Title := 'First';
        AccItems[0].Expanded := S^.AccPick = 'first';
        AccItems[0].Body := AccBody;
        AccItems[0].OnToggle := @OnAccToggleFirst;
        AccItems[1].Title := 'Second';
        AccItems[1].Expanded := S^.AccPick = 'second';
        AccItems[1].Body := AccBody2;
        AccItems[1].OnToggle := @OnAccToggleSecond;
        Result := LuniCol.W(420.0).Gap(8.0).Child(KitAccordionStack(S^.Dark, AccItems));
      end;
    'ui-badge--basic':
      Result := KitBadge('Label', -1, S^.Dark);
    'ui-text-input--playground':
      Result := KitTextInput('input', 'Placeholder', @S^.Input, False, S^.Dark, @OnInputKey);
    'ui-text-input--states':
      Result := LuniCol.Gap(20.0).W(300.0)
        .Child(StoryTextField('ti0', 'Default', '', False, False, S^.Dark))
        .Child(StoryTextField('ti1', 'With value', 'Hello', False, False, S^.Dark))
        .Child(StoryTextField('ti2', 'Invalid', 'Bad', False, True, S^.Dark))
        .Child(StoryTextField('ti3', 'Disabled', '', True, False, S^.Dark))
        .Child(StoryTextField('ti4', 'Disabled with value', 'Readonly', True, False, S^.Dark));
    'ui-select--playground':
      Result := KitSelect('select', 'Select option', S^.SelectOpen, S^.Dark, @OnSelectToggle,
        ['Option A', 'Option B', 'Option C'],
        [@OnSelectOption, @OnSelectOption, @OnSelectOption]);
    'ui-select--grouped':
      Result := LuniCol.Gap(6.0)
        .Child(LuniText('City').Font(TypeLabel).Color(TokTheme(S^.Dark).TextSecondary))
        .Child(KitSelect('select-grouped', 'Pick a fruit', S^.SelectOpen, S^.Dark, @OnSelectToggle,
          ['Boston', 'Miami', 'Atlanta', 'Seattle', 'Denver'],
          [@OnSelectOption, @OnSelectOption, @OnSelectOption, @OnSelectOption, @OnSelectOption]));
    'ui-menu--rich':
      Result := KitSelect('menu-rich', 'Open rich menu', S^.SelectOpen, S^.Dark, @OnSelectToggle,
        ['Text', 'New window', 'Save as...', 'Print'],
        [@OnSelectOption, @OnSelectOption, @OnSelectOption, @OnSelectOption]);
    'rune-markdown--basic':
      begin
        Md := '# Hello' + LineEnding + 'Markdown **basic** story parity.';
        Result := KitMarkdownView('md', Md, S^.Dark);
      end;
    'rune-diff--custom':
      Result := KitSplitDiff('diff', LEFT, RIGHT, S^.Dark);
  else
    Result := LuniRow.Gap(12.0).Wrap
      .Child(KitButton('n', 'Neutral', kvSecondary, S^.Dark, @OnIncrement))
      .Child(KitButton('g', 'Ghost', kvGhost, S^.Dark, @OnIncrement));
  end;
end;

function BuildExplorerView(S: PGalleryState): TEl;
var
  T: TLuniTokTheme;
  Root, Card, HeaderRow, SectionSeg, Body: TEl;
  AppearIdx: Integer;
begin
  T := TokTheme(S^.Dark);
  if S^.Dark then AppearIdx := 0 else AppearIdx := 1;

  HeaderRow := LuniRow.JustifyBetween.WFull.ItemsCenter
    .Child(LuniCol.Gap(2.0)
      .Child(LuniText('Luni Kit Gallery').Font(TypeTitle).Color(T.Text))
      .Child(LuniText('Rune explorer parity (--scene explorer)').Font(TypeLabel).Color(T.TextSecondary)))
    .Child(LuniRow.Gap(8.0).ItemsCenter
      .Child(KitBadge(Format('Count %d', [S^.Count]), 0, S^.Dark))
      .Child(KitSegmented('appearance', ['Dark', 'Light'], AppearIdx, S^.Dark,
        [@OnAppearanceDark, @OnAppearanceLight])));

  SectionSeg := KitSegmented('section', ['Index', 'Controls', 'Inputs', 'Display', 'Data', 'Viz',
    'System'], S^.Section, S^.Dark,
    [@OnSecIndex, @OnSecControls, @OnSecInputs, @OnSecDisplay, @OnSecData, @OnSecViz,
    @OnSecSystem]).WFull;

  Body := BuildSectionBody(S);
  Card := KitCard(S^.Dark, 'main_card').WFull.Grow.Gap(10.0)
    .Child(HeaderRow)
    .Child(SectionSeg)
    .Child(Body);

  Root := LuniCol.WFull.HFull.Center.Fill(T.Bg).Padding(16.0).Gap(10.0).Child(Card);
  Result := Root;
end;

function View(StatePtr: Pointer): TEl;
var
  S: PGalleryState;
  Root: TEl;
begin
  S := StatePtr;
  if (S^.IsolatedStory <> '') and (S^.IsolatedStory <> 'explorer') then
    Root := StoryPinFrame(S, RenderIsolatedStoryBody(S))
  else
    Root := BuildExplorerView(S);

  if S^.ToastOn or (S^.IsolatedStory = 'ui-toast--all-examples') then
    Root.Child(
      KitToast('toast', 'Saved', 1, S^.Dark, @S^.ToastOpacity, @S^.ToastOffsetY)
    );

  if S^.DialogOpen or (S^.IsolatedStory = 'ui-dialog--basic') then
    Root.Child(
      KitDialog('dlg', 'Dialog', 'Basic dialog story parity.', S^.Dark, @OnCloseDialog,
        @OnDialogConfirm, @OnDialogEscape)
    );

  Result := Root;
end;

procedure InitGalleryDefaults(S: PGalleryState);
var
  I: Integer;
begin
  S^.Dark := True;
  S^.Count := 0;
  S^.Section := SEC_INDEX;
  S^.SwitchOn := False;
  S^.Agreed := False;
  S^.Progress := 0.35;
  S^.RadioIdx := 0;
  S^.SegDemoIdx := 0;
  S^.AccordionOpen := False;
  S^.AccPick := '';
  S^.SelectOpen := False;
  S^.DialogOpen := False;
  S^.ToastOn := False;
  S^.TreeExpanded := True;
  S^.TreeSelected := 1;
  S^.VirtualVersion := 1;
  SetLength(S^.VirtualKeys, 120);
  S^.IsolatedStory := 'explorer';
  for I := 0 to High(S^.VirtualKeys) do
    S^.VirtualKeys[I] := 'row_' + IntToStr(I);
end;

procedure ConfigureStoryState(S: PGalleryState; const StoryId: string);
begin
  InitGalleryDefaults(S);
  S^.IsolatedStory := StoryId;
  if StoryId = 'index' then
    S^.Section := SEC_INDEX
  else if StoryId = 'explorer' then
    S^.IsolatedStory := 'explorer';
  if StoryId = 'ui-menu--rich' then
    S^.SelectOpen := True;
  if StoryId = 'ui-select--grouped' then
    S^.SelectOpen := True;
  if StoryId = 'ui-switch--basic' then
    S^.SwitchOn := True;
  if StoryId = 'ui-checkbox--basic' then
    S^.Agreed := True;
  if StoryId = 'components-progress--basic' then
    S^.Progress := 0.6;
  if StoryId = 'ui-dialog--basic' then
    S^.DialogOpen := True;
  if StoryId = 'ui-toast--all-examples' then
  begin
    S^.ToastOn := True;
    LiveFloatSet(S^.ToastOpacity, 1.0);
    LiveFloatSet(S^.ToastOffsetY, 0.0);
  end;
  if StoryId = 'active' then
  begin
    S^.IsolatedStory := 'explorer';
    S^.Count := 42;
    S^.SwitchOn := True;
    S^.Agreed := True;
    S^.Progress := 0.72;
    S^.Section := SEC_CONTROLS;
    S^.Input.SetText('Pure Pascal UI');
  end;
end;

procedure SceneForcedSetup(StatePtr: Pointer);
var
  I: Integer;
  Id: string;
begin
  Id := '';
  I := 1;
  while I <= ParamCount do
  begin
    if (ParamStr(I) = '--scene') and (I < ParamCount) then
      Id := ParamStr(I + 1);
    Inc(I);
  end;
  if Id <> '' then
    ConfigureStoryState(PGalleryState(StatePtr), Id);
end;

procedure ListGalleryScenes;
var
  I: Integer;
begin
  for I := 0 to High(PARITY_STORY_IDS) do
    WriteLn(PARITY_STORY_IDS[I]);
  WriteLn('active');
end;

function MainSceneName: string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= ParamCount do
  begin
    if (ParamStr(I) = '--scene') and (I < ParamCount) then
      Result := ParamStr(I + 1);
    if ParamStr(I) = '--list-scenes' then
    begin
      ListGalleryScenes;
      Halt(0);
    end;
    Inc(I);
  end;
end;

function StoryUsesPinFrame(const SceneId: string): Boolean;
begin
  Result := (SceneId <> '') and (SceneId <> 'explorer') and (SceneId <> 'active');
end;

function OpenCodeInterFontPath: string;
var
  Cands: array[0..3] of string;
  I: Integer;
begin
  Cands[0] := ExpandFileName(IncludeTrailingPathDelimiter(
    ExtractFilePath(ParamStr(0))) + '../assets/fonts/InterVariable.ttf');
  Cands[1] := ExpandFileName(IncludeTrailingPathDelimiter(
    ExtractFileDir(ParamStr(0))) + '../../assets/fonts/InterVariable.ttf');
  Cands[2] := ExpandFileName(IncludeTrailingPathDelimiter(
    GetCurrentDir) + 'assets/fonts/InterVariable.ttf');
  Cands[3] := ExpandFileName(IncludeTrailingPathDelimiter(
    GetCurrentDir) + '../rune/themes/opencode/assets/fonts/InterVariable.ttf');
  for I := 0 to High(Cands) do
    if FileExists(Cands[I]) then
      Exit(Cands[I]);
  Result := Cands[0];
end;

var
  AppState: TGalleryState;
  Spec: TLuniAppSpec;
  SceneId: string;
  I: Integer;
begin
  SceneId := MainSceneName;
  InitGalleryDefaults(@AppState);
  AppState.Input := TLuniTextEdit.Create('Luni kit-gallery');
  AppState.Knobs := TKnobRegistry.Create;
  AppState.Knobs.RegisterFloat('shadow', 12.0, 0.0, 32.0);
  AppState.Knobs.RegisterFloat('radius', 8.0, 0.0, 24.0);
  AppState.Knobs.RegisterBool('motion', True);
  AppState.ToastOpacity := LiveFloatNew(1.0, 0.15);
  AppState.ToastOffsetY := LiveFloatNew(0.0, 0.20);
  try
    Spec := LuniAppSpec('Luni Kit Gallery', GALLERY_W, GALLERY_H, @AppState, @View);
    Spec.FontSansPath := OpenCodeInterFontPath;
    if StoryUsesPinFrame(SceneId) or (SceneId = 'index') then
    begin
      Spec.Width := STORY_VIEW_W;
      Spec.Height := STORY_VIEW_H;
    end;
    for I := 0 to High(PARITY_STORY_IDS) do
      AddAppScene(Spec, PARITY_STORY_IDS[I], @SceneForcedSetup);
    AddAppScene(Spec, 'active', @SceneForcedSetup);
    LuniRun(Spec);
  finally
    AppState.Input.Free;
    AppState.Knobs.Free;
  end;
end.