unit luni_kit;

{$mode objfpc}{$H+}

{ Reusable themable UI components ported from crates/rune-kit for Luni.
  Built 100% over TEl + luni_core_tok + luni_motion_spring + luni_edit.
  Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Classes, Math,
  luni_core_color, luni_core_tok, luni_core_live, luni_motion_spring,
  luni_highlights, luni_mermaid, luni_knobs, luni_tx, luni_el, luni_edit, luni_clipboard;

type
  TKitVariant = (kvPrimary, kvNeutral, kvSecondary, kvGhost);
  TKitAccordionItem = record
    Title: string;
    Expanded: Boolean;
    Body: TEl;
    OnToggle: TLuniPressProc;
  end;

function KitCard(Dark: Boolean; const KeyStr: string = ''): TEl;
function KitBadge(const Caption: string; AccentIdx: Integer; Dark: Boolean): TEl;
function KitButton(const KeyStr, Caption: string; Variant: TKitVariant; Dark: Boolean;
  OnPress: TLuniPressProc): TEl;
function KitSwitch(const KeyStr, LabelStr: string; Checked: Boolean; Dark: Boolean;
  OnToggle: TLuniPressProc): TEl;
function KitCheckbox(const KeyStr, LabelStr: string; Checked: Boolean; Dark: Boolean;
  OnToggle: TLuniPressProc): TEl;
function KitSlider(const KeyStr: string; Value, Width: Single; Dark: Boolean;
  OnStepDec, OnStepInc: TLuniPressProc): TEl;
function KitTabItem(const KeyStr, Caption: string; Active, Dark: Boolean;
  OnSelect: TLuniPressProc): TEl;
function KitScrollArea(const KeyStr: string; W, H: Single; Dark: Boolean): TEl;
function KitProgress(Value, Width: Single; Dark: Boolean): TEl;
function KitProgressLabeled(Value: Single; Dark: Boolean; const LabelStr: string;
  ShowValue: Boolean = True): TEl;
function KitDivider(Dark: Boolean; Width: Single = 0.0): TEl;
function KitRadioItem(const KeyStr, LabelStr: string; Selected, Dark: Boolean;
  OnSelect: TLuniPressProc): TEl;
function KitTextInput(const KeyStr, Placeholder: string; Edit: PLuniTextEdit;
  Focused, Dark: Boolean; OnKey: TLuniKeyProc): TEl;
function KitSegmented(const KeyStr: string; const Labels: array of string;
  SelectedIdx: Integer; Dark: Boolean; OnSelectHandlers: array of TLuniPressProc): TEl;
function KitAccordion(const KeyStr, Title: string; Expanded, Dark: Boolean;
  OnToggle: TLuniPressProc; Body: TEl = nil): TEl;
function KitAccordionStack(Dark: Boolean; const Items: array of TKitAccordionItem): TEl;
function KitDialog(const KeyStr, Title, BodyText: string; Dark: Boolean;
  OnCancel, OnConfirm: TLuniPressProc; OnEscape: TLuniPressTxProc = nil;
  const ConfirmLabel: string = 'Confirm'; const CancelLabel: string = 'Cancel'): TEl;
function KitToast(const KeyStr, MessageText: string; AccentIdx: Integer; Dark: Boolean;
  LiveOpacity: PLiveFloat = nil; LiveOffsetY: PLiveFloat = nil): TEl;
function KitTooltip(const TextStr: string; Dark: Boolean): TEl;
function KitSelect(const KeyStr, SelectedLabel: string; Open, Dark: Boolean;
  OnToggle: TLuniPressProc; const Options: array of string;
  const OnSelectHandlers: array of TLuniPressProc): TEl;
function KitTable(const KeyStr: string; const Headers: array of string;
  const Rows: array of TStringArray; Dark: Boolean): TEl;
function KitTreeRow(const KeyStr, LabelStr: string; Depth: Integer;
  HasChildren, Expanded, Selected, Dark: Boolean; OnToggle, OnSelect: TLuniPressProc): TEl;
function KitBarChart(const KeyStr: string; const Values: array of Single;
  const Labels: array of string; Width, Height: Single; Dark: Boolean): TEl;
function KitCodeView(const KeyStr, CodeText: string; Lang: THighlightLang; Dark: Boolean): TEl;
function KitSplitDiff(const KeyStr: string; const LeftLines, RightLines: array of string;
  Dark: Boolean): TEl;
function KitMarkdownView(const KeyStr, MdText: string; Dark: Boolean): TEl;
function KitMermaidView(const KeyStr, Source: string; W, H: Single; Dark: Boolean): TEl;
function KitKnobsPanel(const KeyStr: string; Reg: TKnobRegistry; Dark: Boolean): TEl;
procedure ApplyKeyToTextEdit(Edit: TLuniTextEdit; const Ev: TLuniKeyEvent);

implementation

uses
  luni_text_layout;

function KitLightOn(A: Single; const Backdrop: TColorLuni): TColorLuni;
begin
  Result := ColorMix(Backdrop, COLOR_WHITE, A);
end;

function KitSegLabelWidth(const Labels: array of string): Single;
var
  I: Integer;
  Font: TLuniTextStyle;
  R: TTextLayoutResult;
  LH, W: Single;
begin
  Font := TypeBody;
  Font.LineHeight := 13.0;
  LH := TextStyleLinePx(Font);
  W := 0.0;
  for I := 0 to High(Labels) do
  begin
    R := MeasureTextLines(Labels[I], Font.Size * 0.56, LH, -1.0);
    if R.Width > W then W := R.Width;
  end;
  Result := W;
end;

function KitCard(Dark: Boolean; const KeyStr: string): TEl;
var
  T: TLuniTokTheme;
begin
  T := TokTheme(Dark);
  Result := LuniCol
    .Key(KeyStr)
    .Padding(SPACE_S6)
    .Gap(SPACE_S3)
    .Radius(RADIUS_LG)
    .Fill(T.Card)
    .Border(1.0, T.CardBorder)
    .Shadow(6.0, 12.0, T.Shadow);
end;

function KitBadge(const Caption: string; AccentIdx: Integer; Dark: Boolean): TEl;
var
  Acc, Bg, BorderC, Ink: TColorLuni;
  Font: TLuniTextStyle;
begin
  if AccentIdx < 0 then
  begin
    Bg := TokTheme(Dark).ControlTrack;
    Ink := TokTheme(Dark).TextSecondary;
    BorderC := TokTheme(Dark).CardBorder;
    Font := TextStyleNew(11.0, 500.0);
    Font.LineHeight := 11.0;
    Result := LuniRow
      .Role('status')
      .Lbl(Caption)
      .H(16.0)
      .Px(4.0)
      .Radius(2.0)
      .Fill(Bg)
      .Border(0.5, BorderC)
      .Center
      .Child(LuniText(Caption).Font(Font).Color(Ink));
    Exit;
  end;
  Acc := TokAccent(AccentIdx, Dark);
  Bg := ColorAlpha(Acc, 0.16);
  BorderC := ColorAlpha(Acc, 0.45);
  Result := LuniRow
    .Padding(6.0)
    .Radius(999.0)
    .Fill(Bg)
    .Border(1.0, BorderC)
    .Center
    .Child(LuniText(Caption).Font(TypeLabel).Color(Acc));
end;

function KitButton(const KeyStr, Caption: string; Variant: TKitVariant; Dark: Boolean;
  OnPress: TLuniPressProc): TEl;
var
  T: TLuniTokTheme;
  Acc, TopC, BotC, HoverC, BorderC, TextC: TColorLuni;
begin
  T := TokTheme(Dark);
  Acc := TokAccent(0, Dark);

  Result := LuniRow
    .Key(KeyStr)
    .Role('button')
    .Lbl(Caption)
    .Focusable(True)
    .Padding(10.0)
    .Radius(RADIUS_MD)
    .Center
    .Motion(SpringSnappy)
    .OnPress(OnPress);

  case Variant of
    kvPrimary:
      begin
        TopC := ColorBrightness(Acc, 1.12);
        BotC := ColorBrightness(Acc, 0.90);
        BorderC := ColorAlpha(COLOR_WHITE, 0.16);
        TextC := COLOR_WHITE;
        Result.Gradient(TopC, BotC)
          .HoverFill(ColorBrightness(Acc, 1.2))
          .Border(1.0, BorderC)
          .Shadow(2.0, 6.0, T.ShadowSoft);
      end;
    kvNeutral:
      begin
        Result.Padding(0)
          .H(24.0)
          .Px(12.0)
          .Fill(T.BgButtonNeutral)
          .HoverFill(T.Hover)
          .PressFill(T.Press)
          .Shadow(1.0, 2.0, T.ShadowSoft);
        TextC := T.Text;
      end;
    kvSecondary:
      begin
        HoverC := ColorMix(T.Card, T.Text, 0.08);
        Result.Fill(T.ControlTrack)
          .HoverFill(HoverC)
          .Border(1.0, T.CardBorder);
        TextC := T.Text;
      end;
    kvGhost:
      begin
        Result.Fill(COLOR_TRANSPARENT)
          .HoverFill(T.Hover);
        TextC := T.TextSecondary;
      end;
  end;

  Result.Child(LuniText(Caption).Font(TypeLabel).Color(TextC));
end;

function KitSwitch(const KeyStr, LabelStr: string; Checked: Boolean; Dark: Boolean;
  OnToggle: TLuniPressProc): TEl;
const
  { Rune Switch::new + ControlSize::Mini (NSSwitch mini table). }
  SW_TW = 36.0;
  SW_TH = 16.0;
  SW_KW = 21.0;
  SW_KH = 14.0;
  SW_INSET = 1.0;
var
  T: TLuniTokTheme;
  KnobX, KnobY: Single;
  TrackBase, SheenBot, KnobC, KnobTop, KnobBorder: TColorLuni;
  Knob, Control: TEl;
  LabelFont: TLuniTextStyle;
  KnobGrey200: TColorLuni;
begin
  T := TokTheme(Dark);
  ColorHex('#f2f2f2', KnobGrey200);
  if Checked then
  begin
    KnobX := SW_TW - SW_INSET - SW_KW;
    TrackBase := T.BgAccent;
    SheenBot := KitLightOn(0.1, TrackBase);
    KnobC := T.KnobOn;
  end
  else
  begin
    KnobX := SW_INSET;
    TrackBase := T.Layer04;
    SheenBot := KitLightOn(0.2, TrackBase);
    KnobC := KnobGrey200;
  end;
  KnobY := (SW_TH - SW_KH) * 0.5;
  KnobTop := KitLightOn(0.14, KnobC);
  KnobBorder := KnobTop;

  Knob := LuniEl
    .Key(KeyStr + '.thumb')
    .Size(SW_KW, SW_KH)
    .Radius(SW_KH * 0.5)
    .Gradient(KnobTop, KnobC)
    .Border(0.5, KnobBorder)
    .Shadow(0.5, 0.5, ColorAlpha(COLOR_BLACK, IfThen(Dark, 0.4, 0.25)))
    .Motion(SpringSnappy)
    .Absolute(KnobX, KnobY);

  Control := LuniEl
    .Key(KeyStr + '.control')
    .Role('switch')
    .Lbl(LabelStr)
    .Checked(Checked)
    .Size(SW_TW, SW_TH)
    .Radius(SW_TH * 0.5)
    .Gradient(TrackBase, SheenBot)
    .InsetShadow(0, -0.5, 0.5, 0, ColorAlpha(COLOR_WHITE, IfThen(Dark, 0.1, 0.08)))
    .Motion(SpringSnappy)
    .Child(Knob);

  LabelFont := TypeSmall;
  LabelFont.LineHeight := 16.0;

  Result := LuniRow
    .Key(KeyStr)
    .Role('switch')
    .Lbl(LabelStr)
    .Checked(Checked)
    .Focusable(True)
    .Gap(8.0)
    .ItemsCenter
    .OnPress(OnToggle)
    .Child(LuniText(LabelStr).Font(LabelFont).Color(T.TextFaint))
    .Child(Control);
end;

function KitCheckbox(const KeyStr, LabelStr: string; Checked: Boolean; Dark: Boolean;
  OnToggle: TLuniPressProc): TEl;
var
  T: TLuniTokTheme;
  BoxFill, BoxBorder: TColorLuni;
  Box, InnerDot: TEl;
begin
  T := TokTheme(Dark);
  if Checked then
  begin
    BoxFill := TokAccent(0, Dark);
    BoxBorder := BoxFill;
  end
  else
  begin
    BoxFill := T.ControlTrack;
    BoxBorder := T.CardBorder;
  end;

  Box := LuniEl
    .Key(KeyStr + '.box')
    .Size(18.0, 18.0)
    .Radius(5.0)
    .Fill(BoxFill)
    .Border(1.0, BoxBorder)
    .Center
    .Motion(SpringSnappy);

  if Checked then
  begin
    InnerDot := LuniEl
      .Key(KeyStr + '.mark')
      .Size(8.0, 8.0)
      .Radius(2.0)
      .Fill(COLOR_WHITE);
    Box.Child(InnerDot);
  end;

  Result := LuniRow
    .Key(KeyStr)
    .Role('checkbox')
    .Lbl(LabelStr)
    .Checked(Checked)
    .Focusable(True)
    .Gap(8.0)
    .Center
    .OnPress(OnToggle)
    .Child(Box)
    .Child(LuniText(LabelStr).Font(TypeBody).Color(T.Text));
end;

function KitSlider(const KeyStr: string; Value, Width: Single; Dark: Boolean;
  OnStepDec, OnStepInc: TLuniPressProc): TEl;
var
  T: TLuniTokTheme;
  V, TrackW, FillW, ThumbX: Single;
  Track, FillBar, Thumb: TEl;
begin
  T := TokTheme(Dark);
  V := Value;
  if V < 0.0 then V := 0.0 else if V > 1.0 then V := 1.0;
  TrackW := Max(40.0, Width);
  FillW := Max(6.0, TrackW * V);
  ThumbX := Max(0.0, Min(TrackW - 14.0, TrackW * V - 7.0));

  FillBar := LuniEl
    .Key(KeyStr + '.fill')
    .Size(FillW, 6.0)
    .Radius(3.0)
    .Fill(TokAccent(0, Dark))
    .Motion(SpringSnappy)
    .Absolute(0.0, 0.0);

  Thumb := LuniEl
    .Key(KeyStr + '.thumb')
    .Size(14.0, 14.0)
    .Radius(7.0)
    .Fill(T.Knob)
    .Shadow(1.0, 3.0, T.KnobShadow)
    .Motion(SpringSnappy)
    .Absolute(ThumbX, -4.0);

  Track := LuniEl
    .Key(KeyStr + '.track')
    .Size(TrackW, 6.0)
    .Radius(3.0)
    .Fill(T.ControlOff)
    .Child(FillBar)
    .Child(Thumb);

  Result := LuniRow
    .Key(KeyStr)
    .Role('slider')
    .Gap(8.0)
    .Center
    .Child(KitButton(KeyStr + '.dec', '-', kvGhost, Dark, OnStepDec).Padding(4.0))
    .Child(Track)
    .Child(KitButton(KeyStr + '.inc', '+', kvGhost, Dark, OnStepInc).Padding(4.0));
end;

function KitTabItem(const KeyStr, Caption: string; Active, Dark: Boolean;
  OnSelect: TLuniPressProc): TEl;
var
  T: TLuniTokTheme;
  Bg, TextC: TColorLuni;
begin
  T := TokTheme(Dark);
  if Active then
  begin
    Bg := ColorAlpha(TokAccent(0, Dark), 0.22);
    TextC := TokAccent(0, Dark);
  end
  else
  begin
    Bg := COLOR_TRANSPARENT;
    TextC := T.TextSecondary;
  end;

  Result := LuniRow
    .Key(KeyStr)
    .Role('tab')
    .Lbl(Caption)
    .Checked(Active)
    .Focusable(True)
    .Padding(8.0)
    .Radius(RADIUS_SM)
    .Fill(Bg)
    .HoverFill(T.Hover)
    .Center
    .Motion(SpringSnappy)
    .OnPress(OnSelect)
    .Child(LuniText(Caption).Font(TypeLabel).Color(TextC));
end;

function KitScrollArea(const KeyStr: string; W, H: Single; Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
begin
  T := TokTheme(Dark);
  Result := LuniCol
    .Key(KeyStr)
    .Size(W, H)
    .Padding(8.0)
    .Gap(6.0)
    .Radius(RADIUS_MD)
    .Fill(T.ControlTrack)
    .Border(1.0, T.CardBorder)
    .ScrollY(True);
end;

function KitProgress(Value, Width: Single; Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
  V, W, FW: Single;
begin
  T := TokTheme(Dark);
  V := Value;
  if V < 0.0 then V := 0.0 else if V > 1.0 then V := 1.0;
  W := Max(24.0, Width);
  FW := W * V;
  Result := LuniEl
    .Size(W, 6.0)
    .Radius(3.0)
    .Fill(T.ControlOff)
    .Child(
      LuniEl
        .Size(FW, 6.0)
        .Radius(3.0)
        .Fill(TokAccent(0, Dark))
        .Motion(SpringSnappy)
        .Absolute(0.0, 0.0)
    );
end;

function KitProgressLabeled(Value: Single; Dark: Boolean; const LabelStr: string;
  ShowValue: Boolean): TEl;
var
  T: TLuniTokTheme;
  V: Single;
  Header, Track, Fill: TEl;
begin
  T := TokTheme(Dark);
  V := Value;
  if V < 0.0 then V := 0.0 else if V > 1.0 then V := 1.0;
  Result := LuniCol.Key('progress').Role('progressbar').WFull.Gap(4.0);
  if (LabelStr <> '') or ShowValue then
  begin
    Header := LuniRow.Key('header').Gap(8.0).ItemsCenter.WFull;
    if LabelStr <> '' then
      Header.Child(LuniText(LabelStr).Font(TypeBody).Color(T.Text));
    Header.Child(LuniEl.Grow(1.0));
    if ShowValue then
      Header.Child(
        LuniText(Format('%d%%', [Round(V * 100)])).Font(TypeBody).Color(T.TextSecondary));
    Result.Child(Header);
  end;
  Track := LuniEl
    .Key('track')
    .WFull
    .H(8.0)
    .Radius(999.0)
    .Fill(T.Bg)
    .Border(1.0, T.CardBorder);
  Fill := LuniEl
    .Key('fill')
    .H(8.0)
    .Radius(999.0)
    .Fill(TokAccent(0, Dark))
    .Motion(SpringSnappy);
  if V > 0.001 then
    Track.Child(Fill.WFrac(V))
  else
    Track.Child(Fill.WFrac(0.001));
  Result.Child(Track);
end;

function KitDivider(Dark: Boolean; Width: Single): TEl;
var
  T: TLuniTokTheme;
begin
  T := TokTheme(Dark);
  if Width > 0.0 then
    Result := LuniEl.Size(Width, 1.0).Fill(T.Separator)
  else
    Result := LuniEl.WFull.H(1.0).Fill(T.Separator);
end;

function KitRadioItem(const KeyStr, LabelStr: string; Selected, Dark: Boolean;
  OnSelect: TLuniPressProc): TEl;
var
  T: TLuniTokTheme;
  Outer, Dot: TEl;
begin
  T := TokTheme(Dark);
  if Selected then
  begin
    Outer := LuniEl
      .Key(KeyStr + '.ring')
      .Size(18.0, 18.0)
      .Radius(9.0)
      .Fill(COLOR_TRANSPARENT)
      .Border(2.0, TokAccent(0, Dark))
      .Center;
    Dot := LuniEl
      .Key(KeyStr + '.dot')
      .Size(8.0, 8.0)
      .Radius(4.0)
      .Fill(TokAccent(0, Dark))
      .Motion(SpringSnappy);
    Outer.Child(Dot);
  end
  else
  begin
    Outer := LuniEl
      .Key(KeyStr + '.ring')
      .Size(18.0, 18.0)
      .Radius(9.0)
      .Fill(T.ControlTrack)
      .Border(1.5, T.CardBorder)
      .Center;
  end;

  Result := LuniRow
    .Key(KeyStr)
    .Role('radio')
    .Lbl(LabelStr)
    .Checked(Selected)
    .Focusable(True)
    .Gap(8.0)
    .Center
    .OnPress(OnSelect)
    .Child(Outer)
    .Child(LuniText(LabelStr).Font(TypeBody).Color(T.Text));
end;

function KitTextInput(const KeyStr, Placeholder: string; Edit: PLuniTextEdit;
  Focused, Dark: Boolean; OnKey: TLuniKeyProc): TEl;
var
  T: TLuniTokTheme;
  BorderC, TextC: TColorLuni;
  DisplayStr: string;
begin
  T := TokTheme(Dark);
  if Focused then
    BorderC := TokAccent(0, Dark)
  else
    BorderC := T.CardBorder;

  if (Edit <> nil) and (Edit^.DisplayText <> '') then
  begin
    DisplayStr := Edit^.DisplayText;
    TextC := T.Text;
  end
  else
  begin
    DisplayStr := Placeholder;
    TextC := T.TextSecondary;
  end;

  Result := LuniRow
    .Key(KeyStr)
    .Role('textbox')
    .Lbl(Placeholder)
    .Focusable(True)
    .Size(240.0, 34.0)
    .Padding(8.0)
    .Radius(RADIUS_MD)
    .Fill(T.ControlTrack)
    .HoverFill(ColorMix(T.ControlTrack, T.Text, 0.05))
    .Border(1.5, BorderC)
    .Motion(SpringSmooth)
    .OnKey(OnKey)
    .TextEditRef(Edit)
    .Child(LuniText(DisplayStr).Font(TypeBody).Color(TextC));
end;

function KitSegmented(const KeyStr: string; const Labels: array of string;
  SelectedIdx: Integer; Dark: Boolean; OnSelectHandlers: array of TLuniPressProc): TEl;
const
  SEG_H = 28.0;
  SEG_PAD_X = 12.0;
var
  T: TLuniTokTheme;
  I, N, Sel: Integer;
  ItemBtn, Ind: TEl;
  Handler: TLuniPressProc;
  TxtC: TColorLuni;
  LabelFont: TLuniTextStyle;
  ColW, TotalW, IndX: Single;
begin
  T := TokTheme(Dark);
  N := High(Labels) + 1;
  if N <= 0 then
    Exit(LuniRow.Key(KeyStr));
  Sel := SelectedIdx;
  if Sel < 0 then Sel := 0;
  if Sel >= N then Sel := N - 1;

  ColW := 2.0 * SEG_PAD_X + KitSegLabelWidth(Labels);
  TotalW := ColW * N;
  IndX := ColW * Sel;

  LabelFont := TypeBody;
  LabelFont.LineHeight := 13.0;

  Result := LuniRow
    .Key(KeyStr)
    .Role('radiogroup')
    .H(SEG_H)
    .W(TotalW)
    .EqualColumns(N)
    .Radius(RADIUS_MD)
    .Fill(T.ControlTrack)
    .Shadow(0.5, 0.5, T.CardBorder)
    .Center;

  Ind := LuniEl
    .Key(KeyStr + '.indicator')
    .H(SEG_H)
    .W(ColW)
    .Radius(RADIUS_MD)
    .Fill(T.Bg)
    .Shadow(0.5, 0.5, T.Separator)
    .Motion(SpringSnappy)
    .Absolute(IndX, 0.0);
  Result.Child(Ind);

  for I := 0 to High(Labels) do
  begin
    if I <= High(OnSelectHandlers) then Handler := OnSelectHandlers[I]
    else Handler := nil;

    if I = Sel then TxtC := T.Text else TxtC := T.TextSecondary;

    ItemBtn := LuniRow
      .Key(KeyStr + '.' + IntToStr(I))
      .Role('radio')
      .Lbl(Labels[I])
      .Checked(I = Sel)
      .Focusable(True)
      .H(SEG_H)
      .Px(SEG_PAD_X)
      .Radius(RADIUS_MD)
      .Fill(COLOR_TRANSPARENT)
      .HoverFill(T.Hover)
      .Center
      .Motion(SpringSnappy)
      .OnPress(Handler)
      .Child(LuniText(Labels[I]).Font(LabelFont).Color(TxtC));
    Result.Child(ItemBtn);
  end;
end;

function KitAccordion(const KeyStr, Title: string; Expanded, Dark: Boolean;
  OnToggle: TLuniPressProc; Body: TEl): TEl;
var
  T: TLuniTokTheme;
  Glyph: string;
  HeaderRow, BodyWrap: TEl;
begin
  T := TokTheme(Dark);
  if Expanded then Glyph := 'v' else Glyph := '>';

  HeaderRow := LuniRow
    .Key(KeyStr + '.header')
    .Role('button')
    .Lbl(Title)
    .Focusable(True)
    .WFull
    .Padding(10.0)
    .Gap(8.0)
    .Radius(RADIUS_MD)
    .Fill(T.ControlTrack)
    .HoverFill(ColorMix(T.ControlTrack, T.Text, 0.06))
    .Border(1.0, T.CardBorder)
    .ItemsCenter
    .OnPress(OnToggle)
    .Child(LuniText(Glyph).Font(TypeLabel).Color(T.TextSecondary))
    .Child(LuniText(Title).Font(TypeBody).Color(T.Text));

  Result := LuniCol
    .Key(KeyStr)
    .Gap(6.0)
    .WFull
    .Child(HeaderRow);

  if Expanded and (Body <> nil) then
  begin
    BodyWrap := LuniCol
      .Key(KeyStr + '.body')
      .WFull
      .Padding(10.0)
      .Radius(RADIUS_MD)
      .Fill(T.Card)
      .Border(1.0, T.CardBorder)
      .Child(Body);
    Result.Child(BodyWrap);
  end;
end;

function KitAccordionStack(Dark: Boolean; const Items: array of TKitAccordionItem): TEl;
var
  T: TLuniTokTheme;
  I: Integer;
  ItemCol, Trigger, Content: TEl;
  Chevron: string;
begin
  T := TokTheme(Dark);
  Result := LuniCol.Key('accordion').Role('group').WFull.Gap(0);
  for I := 0 to High(Items) do
  begin
    if Items[I].Expanded then Chevron := 'v' else Chevron := '>';
    Trigger := LuniRow
      .Key('item' + IntToStr(I) + '.trigger')
      .Role('button')
      .Lbl(Items[I].Title)
      .Focusable(True)
      .WFull
      .Px(12.0)
      .Py(8.0)
      .Gap(8.0)
      .JustifyBetween
      .ItemsCenter
      .Fill(T.Bg)
      .HoverFill(T.Hover)
      .Border(1.0, T.CardBorder)
      .Motion(SpringSnappy)
      .OnPress(Items[I].OnToggle)
      .Child(LuniText(Items[I].Title).Font(TypeBody).Color(T.Text))
      .Child(LuniText(Chevron).Font(TypeLabel).Color(T.TextSecondary));

    ItemCol := LuniCol.Key('item' + IntToStr(I)).WFull.Child(Trigger);
    if Items[I].Expanded and (Items[I].Body <> nil) then
    begin
      Content := LuniCol
        .Key('content')
        .Role('region')
        .Lbl(Items[I].Title)
        .WFull
        .Fill(T.ControlTrack)
        .Border(1.0, T.CardBorder)
        .Child(
          LuniRow.Py(8.0).WFull.Child(Items[I].Body)
        );
      ItemCol.Child(Content);
    end;
    Result.Child(ItemCol);
  end;
end;

function KitDialog(const KeyStr, Title, BodyText: string; Dark: Boolean;
  OnCancel, OnConfirm: TLuniPressProc; OnEscape: TLuniPressTxProc;
  const ConfirmLabel, CancelLabel: string): TEl;
var
  T: TLuniTokTheme;
  ScrimColor: TColorLuni;
  CardEl, ActionsEl: TEl;
begin
  T := TokTheme(Dark);
  if Dark then ScrimColor := LuniRgba(0.0, 0.0, 0.0, 0.58)
  else ScrimColor := LuniRgba(0.05, 0.07, 0.12, 0.42);

  ActionsEl := LuniRow
    .Gap(8.0)
    .JustifyEnd
    .WFull
    .Child(KitButton(KeyStr + '.cancel', CancelLabel, kvSecondary, Dark, OnCancel))
    .Child(KitButton(KeyStr + '.confirm', ConfirmLabel, kvPrimary, Dark, OnConfirm));

  CardEl := LuniCol
    .Key(KeyStr + '.card')
    .Role('dialog')
    .Lbl(Title)
    .W(360.0)
    .Padding(SPACE_S6)
    .Gap(SPACE_S3)
    .Radius(RADIUS_LG)
    .Fill(T.Card)
    .Border(1.0, T.CardBorder)
    .Shadow(10.0, 24.0, T.Shadow)
    .Motion(SpringSnappy)
    .Child(LuniText(Title).Font(TypeTitle).Color(T.Text))
    .Child(LuniText(BodyText).Font(TypeBody).Color(T.TextSecondary).Wrap)
    .Child(ActionsEl);

  Result := LuniCol
    .Key(KeyStr)
    .Modal(True)
    .WFull
    .HFull
    .Fill(ScrimColor)
    .Center
    .OnEscape(OnEscape)
    .Child(CardEl);
end;

function KitToast(const KeyStr, MessageText: string; AccentIdx: Integer; Dark: Boolean;
  LiveOpacity: PLiveFloat; LiveOffsetY: PLiveFloat): TEl;
var
  T: TLuniTokTheme;
  Acc: TColorLuni;
begin
  T := TokTheme(Dark);
  Acc := TokAccent(AccentIdx, Dark);
  Result := LuniRow
    .Key(KeyStr)
    .Role('status')
    .Lbl(MessageText)
    .Padding(12.0)
    .Px(16.0)
    .Gap(10.0)
    .Radius(RADIUS_MD)
    .Fill(T.Card)
    .Border(1.0, ColorAlpha(Acc, 0.55))
    .Shadow(6.0, 14.0, T.Shadow)
    .ItemsCenter
    .LiveOpacity(LiveOpacity)
    .LiveOffsetY(LiveOffsetY)
    .Child(LuniEl.Size(8.0, 8.0).Radius(4.0).Fill(Acc))
    .Child(LuniText(MessageText).Font(TypeBody).Color(T.Text));
end;

function KitTooltip(const TextStr: string; Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
begin
  T := TokTheme(Dark);
  Result := LuniRow
    .Padding(6.0)
    .Px(10.0)
    .Radius(RADIUS_SM)
    .Fill(T.Card)
    .Border(1.0, T.CardBorder)
    .Shadow(4.0, 10.0, T.Shadow)
    .Child(LuniText(TextStr).Font(TypeLabel).Color(T.Text));
end;

function KitSelect(const KeyStr, SelectedLabel: string; Open, Dark: Boolean;
  OnToggle: TLuniPressProc; const Options: array of string;
  const OnSelectHandlers: array of TLuniPressProc): TEl;
var
  T: TLuniTokTheme;
  I: Integer;
  Trigger, DropList, OptBtn: TEl;
  Hdl: TLuniPressProc;
  ArrowStr: string;
begin
  T := TokTheme(Dark);
  if Open then ArrowStr := '^' else ArrowStr := 'v';

  Trigger := LuniRow
    .Key(KeyStr + '.trigger')
    .Role('combobox')
    .Lbl(SelectedLabel)
    .Focusable(True)
    .Size(200.0, 34.0)
    .Padding(8.0)
    .Px(12.0)
    .Radius(RADIUS_MD)
    .Fill(T.ControlTrack)
    .HoverFill(ColorMix(T.ControlTrack, T.Text, 0.08))
    .Border(1.0, T.CardBorder)
    .JustifyBetween
    .ItemsCenter
    .OnPress(OnToggle)
    .Child(LuniText(SelectedLabel).Font(TypeBody).Color(T.Text))
    .Child(LuniText(ArrowStr).Font(TypeLabel).Color(T.TextSecondary));

  Result := LuniCol.Key(KeyStr).Gap(4.0).Child(Trigger);

  if Open and (Length(Options) > 0) then
  begin
    DropList := LuniCol
      .Key(KeyStr + '.menu')
      .W(200.0)
      .Padding(4.0)
      .Gap(2.0)
      .Radius(RADIUS_MD)
      .Fill(T.Card)
      .Border(1.0, T.CardBorder)
      .Shadow(8.0, 18.0, T.Shadow);

    for I := 0 to High(Options) do
    begin
      if I <= High(OnSelectHandlers) then Hdl := OnSelectHandlers[I] else Hdl := nil;
      OptBtn := LuniRow
        .Key(KeyStr + '.opt.' + IntToStr(I))
        .Role('option')
        .Lbl(Options[I])
        .Focusable(True)
        .WFull
        .Padding(6.0)
        .Px(10.0)
        .Radius(RADIUS_SM)
        .Fill(COLOR_TRANSPARENT)
        .HoverFill(ColorMix(T.ControlTrack, TokAccent(0, Dark), 0.16))
        .ItemsCenter
        .OnPress(Hdl)
        .Child(LuniText(Options[I]).Font(TypeBody).Color(T.Text));
      DropList.Child(OptBtn);
    end;
    Result.Child(DropList);
  end;
end;

function KitTable(const KeyStr: string; const Headers: array of string;
  const Rows: array of TStringArray; Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
  Cols, R, C: Integer;
  HeaderRow, DataRow: TEl;
  CellTxt: string;
begin
  T := TokTheme(Dark);
  Cols := Length(Headers);
  if Cols <= 0 then Cols := 1;

  Result := LuniCol
    .Key(KeyStr)
    .Role('table')
    .WFull
    .Radius(RADIUS_MD)
    .Fill(T.Card)
    .Border(1.0, T.CardBorder)
    .Padding(8.0)
    .Gap(4.0);

  HeaderRow := LuniRow.Key(KeyStr + '.hdr').WFull.Gap(8.0).EqualColumns(Cols).Padding(6.0);
  for C := 0 to High(Headers) do
    HeaderRow.Child(LuniText(Headers[C]).Font(TypeLabel).Color(T.TextSecondary));
  Result.Child(HeaderRow).Child(KitDivider(Dark));

  for R := 0 to High(Rows) do
  begin
    DataRow := LuniRow
      .Key(KeyStr + '.row.' + IntToStr(R))
      .WFull
      .Gap(8.0)
      .EqualColumns(Cols)
      .Padding(6.0)
      .Radius(RADIUS_SM);
    if (R mod 2) = 1 then
      DataRow.Fill(ColorAlpha(T.ControlTrack, 0.45));
    for C := 0 to Cols - 1 do
    begin
      if C <= High(Rows[R]) then CellTxt := Rows[R][C] else CellTxt := '';
      DataRow.Child(LuniText(CellTxt).Font(TypeBody).Color(T.Text));
    end;
    Result.Child(DataRow);
  end;
end;

function KitTreeRow(const KeyStr, LabelStr: string; Depth: Integer;
  HasChildren, Expanded, Selected, Dark: Boolean; OnToggle, OnSelect: TLuniPressProc): TEl;
var
  T: TLuniTokTheme;
  Bg, TxtC: TColorLuni;
  ArrowStr: string;
  IndentW: Single;
  ArrowEl: TEl;
begin
  T := TokTheme(Dark);
  if Selected then
  begin
    Bg := ColorAlpha(TokAccent(0, Dark), 0.22);
    TxtC := T.Text;
  end
  else
  begin
    Bg := COLOR_TRANSPARENT;
    TxtC := T.TextSecondary;
  end;

  IndentW := Max(0, Depth) * 16.0;
  if not HasChildren then ArrowStr := ' '
  else if Expanded then ArrowStr := 'v'
  else ArrowStr := '>';

  ArrowEl := LuniEl.Key(KeyStr + '.exp').Size(18.0, 18.0).Center
    .OnPress(OnToggle)
    .Child(LuniText(ArrowStr).Font(TypeLabel).Color(T.TextSecondary));

  Result := LuniRow
    .Key(KeyStr)
    .Role('treeitem')
    .Lbl(LabelStr)
    .Focusable(True)
    .WFull
    .Padding(4.0)
    .Gap(6.0)
    .Radius(RADIUS_SM)
    .Fill(Bg)
    .HoverFill(ColorAlpha(T.ControlTrack, 0.6))
    .ItemsCenter
    .OnPress(OnSelect)
    .Child(LuniEl.Size(IndentW, 1.0))
    .Child(ArrowEl)
    .Child(LuniText(LabelStr).Font(TypeBody).Color(TxtC));
end;

function KitBarChart(const KeyStr: string; const Values: array of Single;
  const Labels: array of string; Width, Height: Single; Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
  I: Integer;
  MaxV, ChartH, BarH, Frac: Single;
  BarsRow, ColItem: TEl;
  LblTxt: string;
begin
  T := TokTheme(Dark);
  MaxV := 1e-3;
  for I := 0 to High(Values) do
    if Values[I] > MaxV then MaxV := Values[I];

  ChartH := Max(48.0, Height - 28.0);
  BarsRow := LuniRow.WFull.H(ChartH).Gap(8.0).ItemsEnd;

  for I := 0 to High(Values) do
  begin
    Frac := EnsureRange(Values[I] / MaxV, 0.0, 1.0);
    BarH := Max(4.0, Frac * ChartH);
    if I <= High(Labels) then LblTxt := Labels[I] else LblTxt := IntToStr(I);
    ColItem := LuniCol
      .Key(KeyStr + '.bar.' + IntToStr(I))
      .Grow(1.0)
      .Gap(4.0)
      .ItemsCenter
      .JustifyEnd
      .Child(
        LuniEl.WFull.H(BarH).Radius(4.0)
          .Fill(TokAccent(I mod 4, Dark))
          .Motion(SpringSnappy)
      )
      .Child(LuniText(LblTxt).Font(TypeLabel).Color(T.TextSecondary));
    BarsRow.Child(ColItem);
  end;

  Result := LuniCol
    .Key(KeyStr)
    .Size(Max(120.0, Width), Max(72.0, Height))
    .Padding(10.0)
    .Radius(RADIUS_MD)
    .Fill(T.Card)
    .Border(1.0, T.CardBorder)
    .Child(BarsRow);
end;

function KitCodeView(const KeyStr, CodeText: string; Lang: THighlightLang; Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
  SL: TStringList;
  I, J: Integer;
  InBlock: Boolean;
  Spans: THighlightSpanArray;
  LineRow: TEl;
  MonoStyle: TLuniTextStyle;
  SegStr: string;
begin
  T := TokTheme(Dark);
  MonoStyle := TypeBody;
  MonoStyle.Family := lfMono;
  MonoStyle.Size := 13.0;

  Result := LuniCol
    .Key(KeyStr)
    .WFull
    .Padding(10.0)
    .Gap(3.0)
    .Radius(RADIUS_MD)
    .Fill(T.ControlTrack)
    .Border(1.0, T.CardBorder);

  SL := TStringList.Create;
  try
    SL.Text := CodeText;
    InBlock := False;
    for I := 0 to SL.Count - 1 do
    begin
      Spans := HighlightLine(SL[I], Lang, InBlock);
      LineRow := LuniRow.WFull.Gap(0.0);
      if Length(Spans) = 0 then
        LineRow.Child(LuniText(' ').Font(MonoStyle).Color(T.Text))
      else
        for J := 0 to High(Spans) do
        begin
          SegStr := Copy(SL[I], Spans[J].StartIdx, Spans[J].Len);
          LineRow.Child(LuniText(SegStr).Font(MonoStyle).Color(HighlightRoleColor(Spans[J].Role, Dark)));
        end;
      Result.Child(LineRow);
    end;
  finally
    SL.Free;
  end;
end;

function KitSplitDiff(const KeyStr: string; const LeftLines, RightLines: array of string;
  Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
  I, Rows: Integer;
  LStr, RStr: string;
  Changed: Boolean;
  RowEl, LeftCell, RightCell: TEl;
  MonoStyle: TLuniTextStyle;
  DelBg, AddBg: TColorLuni;
begin
  T := TokTheme(Dark);
  MonoStyle := TypeBody;
  MonoStyle.Family := lfMono;
  MonoStyle.Size := 13.0;
  DelBg := ColorAlpha(Oklch(0.62, 0.18, 25.0), 0.22);
  AddBg := ColorAlpha(Oklch(0.68, 0.17, 145.0), 0.22);

  Result := LuniCol
    .Key(KeyStr)
    .WFull
    .Padding(8.0)
    .Gap(2.0)
    .Radius(RADIUS_MD)
    .Fill(T.Card)
    .Border(1.0, T.CardBorder);

  Rows := Max(Length(LeftLines), Length(RightLines));
  for I := 0 to Rows - 1 do
  begin
    if I <= High(LeftLines) then LStr := LeftLines[I] else LStr := '';
    if I <= High(RightLines) then RStr := RightLines[I] else RStr := '';
    Changed := LStr <> RStr;

    LeftCell := LuniRow.Padding(4.0).Px(8.0).Radius(4.0);
    RightCell := LuniRow.Padding(4.0).Px(8.0).Radius(4.0);
    if Changed and (LStr <> '') then LeftCell.Fill(DelBg);
    if Changed and (RStr <> '') then RightCell.Fill(AddBg);

    LeftCell.Child(LuniText(LStr).Font(MonoStyle).Color(T.Text));
    RightCell.Child(LuniText(RStr).Font(MonoStyle).Color(T.Text));

    RowEl := LuniRow.WFull.Gap(8.0).EqualColumns(2)
      .Child(LeftCell)
      .Child(RightCell);
    Result.Child(RowEl);
  end;
end;

function KitMarkdownView(const KeyStr, MdText: string; Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
  SL: TStringList;
  I: Integer;
  Line: string;
begin
  T := TokTheme(Dark);
  Result := LuniCol.Key(KeyStr).WFull.Gap(6.0);
  SL := TStringList.Create;
  try
    SL.Text := MdText;
    for I := 0 to SL.Count - 1 do
    begin
      Line := TrimRight(SL[I]);
      if Line = '' then Continue;
      if Pos('# ', Line) = 1 then
        Result.Child(LuniText(Copy(Line, 3, Length(Line))).Font(TypeTitle).Color(T.Text).Wrap)
      else if Pos('## ', Line) = 1 then
        Result.Child(LuniText(Copy(Line, 4, Length(Line))).Font(TypeTitle).Color(TokAccent(0, Dark)).Wrap)
      else if Pos('> ', Line) = 1 then
        Result.Child(
          LuniRow.WFull.Padding(6.0).Px(10.0).Radius(4.0).Fill(ColorAlpha(TokAccent(0, Dark), 0.12))
            .Child(LuniText(Copy(Line, 3, Length(Line))).Font(TypeBody).Color(T.TextSecondary).Wrap)
        )
      else
        Result.Child(LuniText(Line).Font(TypeBody).Color(T.Text).Wrap);
    end;
  finally
    SL.Free;
  end;
end;

function KitMermaidView(const KeyStr, Source: string; W, H: Single; Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
begin
  T := TokTheme(Dark);
  Result := LuniCol
    .Key(KeyStr)
    .Size(W, H)
    .Padding(8.0)
    .Radius(RADIUS_MD)
    .Fill(T.ControlTrack)
    .Border(1.0, T.CardBorder)
    .Child(LuniCanvas(RenderMermaidToShape(Source, Dark)).WFull.HFull);
end;

function KitKnobsPanel(const KeyStr: string; Reg: TKnobRegistry; Dark: Boolean): TEl;
var
  T: TLuniTokTheme;
  I: Integer;
  E: TKnobEntry;
  RowEl: TEl;
begin
  T := TokTheme(Dark);
  Result := KitCard(Dark, KeyStr).Gap(6.0)
    .Child(LuniText('Knobs').Font(TypeTitle).Color(T.Text));
  if Reg = nil then Exit;
  for I := 0 to Reg.Count - 1 do
  begin
    E := Reg.EntryAt(I);
    RowEl := LuniRow.WFull.JustifyBetween.ItemsCenter
      .Child(LuniText(E.Name).Font(TypeLabel).Color(T.TextSecondary));
    if E.Kind = kkFloat then
      RowEl.Child(LuniText(FormatFloat('0.##', E.FloatVal)).Font(TypeBody).Color(T.Text))
    else if E.BoolVal then
      RowEl.Child(LuniText('true').Font(TypeBody).Color(TokAccent(0, Dark)))
    else
      RowEl.Child(LuniText('false').Font(TypeBody).Color(T.TextSecondary));
    Result.Child(RowEl);
  end;
end;

procedure ApplyKeyToTextEdit(Edit: TLuniTextEdit; const Ev: TLuniKeyEvent);
var
  ClipStr: string;
begin
  if Edit = nil then Exit;
  if Ev.Ctrl and ((Ev.Text = 'z') or (Ev.Text = 'Z')) then
  begin
    if Ev.Shift then Edit.Redo else Edit.Undo;
    Exit;
  end;
  if Ev.Ctrl and ((Ev.Text = 'a') or (Ev.Text = 'A')) then
  begin
    Edit.SelectAll;
    Exit;
  end;
  if Ev.Ctrl and ((Ev.Text = 'c') or (Ev.Text = 'C')) then
  begin
    if Edit.HasSelection then ClipboardWriteText(Edit.SelectedText)
    else ClipboardWriteText(Edit.Text);
    Exit;
  end;
  if Ev.Ctrl and ((Ev.Text = 'x') or (Ev.Text = 'X')) then
  begin
    if Edit.HasSelection then
    begin
      ClipboardWriteText(Edit.SelectedText);
      Edit.InsertText('');
    end;
    Exit;
  end;
  if Ev.Ctrl and ((Ev.Text = 'v') or (Ev.Text = 'V')) then
  begin
    ClipStr := ClipboardReadText;
    if ClipStr <> '' then Edit.InsertText(ClipStr);
    Exit;
  end;
  case Ev.Code of
    lkBackspace: Edit.Backspace;
    lkDelete: Edit.DeleteForward;
    lkLeft: Edit.MoveLeft(Ev.Shift);
    lkRight: Edit.MoveRight(Ev.Shift);
    lkHome: Edit.MoveHome(Ev.Shift);
    lkEnd: Edit.MoveEnd(Ev.Shift);
    lkSpace: Edit.InsertText(' ');
    lkChar:
      if Ev.Text <> '' then
        Edit.InsertText(Ev.Text);
  end;
end;

end.
