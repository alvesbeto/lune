unit luni_core_tok;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/tok.rs for Luni.
  Design tokens: colour, space, radius, typography, and motion presets. }

interface

uses
  luni_core_color, luni_motion_spring;

const
  SPACE_S1: Single = 4.0;
  SPACE_S2: Single = 8.0;
  SPACE_S3: Single = 12.0;
  SPACE_S6: Single = 24.0;

  RADIUS_SM: Single = 6.0;
  RADIUS_MD: Single = 8.0;
  RADIUS_LG: Single = 12.0;

type
  TLuniFamily = (lfSans, lfMono, lfNamed, lfSystemMono);
  TLuniOpticalSizeKind = (losAuto, losFontDefault, losFixed);

  TLuniTextStyle = record
    Size: Single;
    Weight: Single;
    Family: TLuniFamily;
    FamilyName: string;
    LineHeight: Single;
    Tracking: Single;
    OpticalSize: TLuniOpticalSizeKind;
    OpticalSizeFixed: Single;
    Italic: Boolean;
  end;

  TLuniTokTheme = record
    Bg: TColorLuni;
    Card: TColorLuni;
    CardBorder: TColorLuni;
    Text: TColorLuni;
    TextSecondary: TColorLuni;
    Separator: TColorLuni;
    ControlTrack: TColorLuni;
    ControlOff: TColorLuni;
    Indicator: TColorLuni;
    Knob: TColorLuni;
    Hover: TColorLuni;
    Press: TColorLuni;
    Shadow: TColorLuni;
    ShadowSoft: TColorLuni;
    Edge: TColorLuni;
    KnobShadow: TColorLuni;
    { OpenCode kit controls (Switch::raised_switch, Button neutral). }
    Layer04: TColorLuni;
    TextFaint: TColorLuni;
    BgAccent: TColorLuni;
    BgButtonNeutral: TColorLuni;
    KnobOn: TColorLuni;
  end;

function TextStyleNew(Size, Weight: Single): TLuniTextStyle;
function TextStyleLinePx(const S: TLuniTextStyle): Single;

function TypeBody: TLuniTextStyle;
function TypeLabel: TLuniTextStyle;
function TypeSmall: TLuniTextStyle;
function TypeSection: TLuniTextStyle;
function TypeTitle: TLuniTextStyle;
function TypeMonoCaption: TLuniTextStyle;

function TokTheme(Dark: Boolean): TLuniTokTheme;
function TokAccent(Idx: Integer; Dark: Boolean): TColorLuni;
function MotionLead: TSpring;

implementation

function TextStyleNew(Size, Weight: Single): TLuniTextStyle;
begin
  Result := Default(TLuniTextStyle);
  Result.Size := Size;
  Result.Weight := Weight;
  Result.Family := lfSans;
  Result.OpticalSize := losAuto;
end;

function TextStyleLinePx(const S: TLuniTextStyle): Single;
begin
  if S.LineHeight > 0.0 then
    Result := S.LineHeight
  else
    Result := S.Size * 1.25;
end;

function TypeBody: TLuniTextStyle; begin Result := TextStyleNew(13.0, 400.0); end;
function TypeLabel: TLuniTextStyle; begin Result := TextStyleNew(12.0, 500.0); end;

function TypeSmall: TLuniTextStyle;
begin
  { OpenCode k.ty.small: Inter 11 / 440 / lh 12, tracking 0.05. }
  Result := TextStyleNew(11.0, 440.0);
  Result.LineHeight := 12.0;
  Result.Tracking := 0.05;
end;

function TypeSection: TLuniTextStyle; begin Result := TextStyleNew(11.5, 600.0); end;
function TypeTitle: TLuniTextStyle; begin Result := TextStyleNew(13.0, 600.0); end;
function TypeMonoCaption: TLuniTextStyle; begin Result := TextStyleNew(12.0, 500.0); Result.Family := lfMono; end;

function MotionLead: TSpring;
begin
  Result := SpringNew(0.2, 0.0);
end;

function TokTheme(Dark: Boolean): TLuniTokTheme;
begin
  if Dark then
  begin
    Result.Bg := Oklch(0.185, 0.004, 265.0);
    Result.Card := Oklch(0.232, 0.005, 265.0);
    Result.CardBorder := Oklcha(1.0, 0.0, 0.0, 0.05);
    Result.Text := Oklch(0.955, 0.003, 265.0);
    Result.TextSecondary := Oklch(0.72, 0.008, 265.0);
    Result.Separator := Oklcha(1.0, 0.0, 0.0, 0.055);
    Result.ControlTrack := Oklcha(1.0, 0.0, 0.0, 0.05);
    Result.ControlOff := Oklcha(1.0, 0.0, 0.0, 0.085);
    Result.Indicator := Oklch(0.43, 0.006, 265.0);
    Result.Knob := Oklch(0.985, 0.0, 0.0);
    Result.Hover := Oklcha(1.0, 0.0, 0.0, 0.016);
    Result.Press := Oklcha(1.0, 0.0, 0.0, 0.03);
    Result.Shadow := Oklcha(0.0, 0.0, 0.0, 0.42);
    Result.ShadowSoft := Oklcha(0.0, 0.0, 0.0, 0.28);
    Result.Edge := Oklcha(0.0, 0.0, 0.0, 0.3);
    Result.KnobShadow := Oklcha(0.0, 0.0, 0.0, 0.3);
    ColorHex('#5c5c5c', Result.Layer04);
    ColorHex('#808080', Result.TextFaint);
    ColorHex('#3b5cf6', Result.BgAccent);
    ColorHex('#ffffff0f', Result.BgButtonNeutral);
    ColorHex('#eeeeee', Result.KnobOn);
  end
  else
  begin
    Result.Bg := Oklch(0.958, 0.004, 265.0);
    Result.Card := Oklch(1.0, 0.0, 0.0);
    Result.CardBorder := Oklcha(0.0, 0.0, 0.0, 0.1);
    Result.Text := Oklch(0.225, 0.006, 265.0);
    Result.TextSecondary := Oklch(0.5, 0.01, 265.0);
    Result.Separator := Oklcha(0.0, 0.0, 0.0, 0.13);
    Result.ControlTrack := Oklcha(0.2, 0.01, 265.0, 0.13);
    Result.ControlOff := Oklcha(0.2, 0.01, 265.0, 0.24);
    Result.Indicator := Oklch(1.0, 0.0, 0.0);
    Result.Knob := Oklch(1.0, 0.0, 0.0);
    Result.Hover := Oklcha(0.2, 0.01, 265.0, 0.07);
    Result.Press := Oklcha(0.2, 0.01, 265.0, 0.12);
    Result.Shadow := Oklcha(0.2, 0.02, 265.0, 0.16);
    Result.ShadowSoft := Oklcha(0.2, 0.02, 265.0, 0.07);
    Result.Edge := Oklcha(0.2, 0.02, 265.0, 0.2);
    Result.KnobShadow := Oklcha(0.2, 0.02, 265.0, 0.3);
    ColorHex('#dbdbdb', Result.Layer04);
    ColorHex('#808080', Result.TextFaint);
    ColorHex('#3b5cf6', Result.BgAccent);
    ColorHex('#ffffffff', Result.BgButtonNeutral);
    ColorHex('#eeeeee', Result.KnobOn);
  end;
end;

function TokAccent(Idx: Integer; Dark: Boolean): TColorLuni;
var
  L: Single;
begin
  if Dark then L := 0.66 else L := 0.6;
  case ((Idx mod 6) + 6) mod 6 of
    0: Result := Oklch(L, 0.17, 256.0);
    1: Result := Oklch(L, 0.18, 300.0);
    2: Result := Oklch(L + 0.02, 0.19, 357.0);
    3: Result := Oklch(L + 0.08, 0.16, 58.0);
    4: Result := Oklch(L + 0.04, 0.16, 152.0);
  else
    Result := Oklch(L - 0.02, 0.012, 265.0);
  end;
end;

end.
