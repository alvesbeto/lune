unit luni_kit;

{$mode objfpc}{$H+}

{ Reusable themable UI components ported from crates/rune-kit for Luni.
  Built 100% over TEl + luni_core_tok + luni_motion_spring + luni_edit.
  Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Math,
  luni_core_color, luni_core_tok, luni_motion_spring, luni_el, luni_edit;

type
  TKitVariant = (kvPrimary, kvSecondary, kvGhost);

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
function KitTextInput(const KeyStr, Placeholder: string; Edit: TLuniTextEdit;
  Focused, Dark: Boolean; OnKey: TLuniKeyProc): TEl;
procedure ApplyKeyToTextEdit(Edit: TLuniTextEdit; const Ev: TLuniKeyEvent);

implementation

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
  Acc, Bg, BorderC: TColorLuni;
begin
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
var
  T: TLuniTokTheme;
  KnobX: Single;
  TrackFill: TColorLuni;
  Knob: TEl;
begin
  T := TokTheme(Dark);
  if Checked then
  begin
    KnobX := 18.0;
    TrackFill := TokAccent(0, Dark);
  end
  else
  begin
    KnobX := 2.0;
    TrackFill := T.ControlOff;
  end;

  Knob := LuniEl
    .Key(KeyStr + '.knob')
    .Size(18.0, 18.0)
    .Radius(9.0)
    .Fill(T.Knob)
    .Shadow(1.0, 2.0, T.KnobShadow)
    .Absolute(KnobX, 2.0);

  Result := LuniEl
    .Key(KeyStr)
    .Role('switch')
    .Lbl(LabelStr)
    .Checked(Checked)
    .Focusable(True)
    .Size(38.0, 22.0)
    .Radius(11.0)
    .Fill(TrackFill)
    .Motion(SpringSnappy)
    .OnPress(OnToggle)
    .Child(Knob);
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

function KitTextInput(const KeyStr, Placeholder: string; Edit: TLuniTextEdit;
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

  if (Edit <> nil) and (Edit.Text <> '') then
  begin
    DisplayStr := Edit.Text;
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
    .Child(LuniText(DisplayStr).Font(TypeBody).Color(TextC));
end;

procedure ApplyKeyToTextEdit(Edit: TLuniTextEdit; const Ev: TLuniKeyEvent);
begin
  if Edit = nil then Exit;
  if Ev.Ctrl and ((Ev.Text = 'z') or (Ev.Text = 'Z')) then
  begin
    if Ev.Shift then Edit.Redo else Edit.Undo;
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
