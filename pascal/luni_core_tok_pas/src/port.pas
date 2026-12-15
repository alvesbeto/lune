unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/tok.rs (spacing, text styles, theme, accent). }

interface

uses
  SysUtils, Math;

type
  TColorLuni = packed record
    R, G, B, A: Single;
  end;

  TLuniTextStyle = record
    Size, Weight, LineHeight, Tracking: Single;
  end;

  TMotionSpring = record
    Stiffness, Damping: Single;
  end;

function TextStyleNew(Size, Weight: Single): TLuniTextStyle;
function TextStyleLinePx(const S: TLuniTextStyle): Single;
function TypeBody: TLuniTextStyle;
function TypeSmall: TLuniTextStyle;
function MotionLead: TMotionSpring;

function SrgbDecode(C: Single): Single;
function SrgbEncode(C: Single): Single;
function Oklch(L, C, H: Single): TColorLuni;
function Oklcha(L, C, H, A: Single): TColorLuni;
function TokThemeBgL(Dark: Boolean): Single;
function TokAccentHue(Index: Integer; Dark: Boolean): Single;

implementation

function TextStyleNew(Size, Weight: Single): TLuniTextStyle;
begin
  Result.Size := Size;
  Result.Weight := Weight;
  Result.LineHeight := 0.0;
  Result.Tracking := 0.0;
end;

function TextStyleLinePx(const S: TLuniTextStyle): Single;
begin
  if S.LineHeight > 0.0 then Result := S.LineHeight else Result := S.Size * 1.25;
end;

function TypeBody: TLuniTextStyle; begin Result := TextStyleNew(13.0, 400.0); end;

function TypeSmall: TLuniTextStyle;
begin
  Result := TextStyleNew(11.0, 440.0);
  Result.LineHeight := 12.0;
  Result.Tracking := 0.05;
end;

function MotionLead: TMotionSpring;
begin
  Result.Stiffness := 0.2;
  Result.Damping := 0.0;
end;

function SrgbDecode(C: Single): Single;
begin
  if C <= 0.04045 then Exit(C / 12.92);
  Result := Power((C + 0.055) / 1.055, 2.4);
end;

function SrgbEncode(C: Single): Single;
begin
  if C <= 0.0031308 then Exit(12.92 * C);
  Result := 1.055 * Power(C, 1.0 / 2.4) - 0.055;
end;

function Oklch(L, C, H: Single): TColorLuni;
begin
  Result := Oklcha(L, C, H, 1.0);
end;

function Oklcha(L, C, H, A: Single): TColorLuni;
var
  Ahd, Sh, Ch, L_, a_, b_, L3, M1, M2, R, G, B: Double;
begin
  Ahd := H * Pi / 180.0;
  Sh := Sin(Ahd);
  Ch := Cos(Ahd);
  L_ := L;
  a_ := C * Ch;
  b_ := C * Sh;
  L3 := L_ + 0.3963377774 * a_ + 0.2158037573 * b_;
  M1 := L_ - 0.1055613458 * a_ - 0.0638541728 * b_;
  M2 := L_ - 0.0894841775 * a_ - 1.2914855480 * b_;
  L3 := L3 * L3 * L3;
  M1 := M1 * M1 * M1;
  M2 := M2 * M2 * M2;
  R := 4.0767416621 * L3 - 3.3077115913 * M1 + 0.2309699292 * M2;
  G := -1.2684380046 * L3 + 2.6097574011 * M1 - 0.3413193965 * M2;
  B := -0.0041960863 * L3 - 0.7034186147 * M1 + 1.7076147010 * M2;
  Result.R := SrgbEncode(R);
  Result.G := SrgbEncode(G);
  Result.B := SrgbEncode(B);
  Result.A := A;
end;

function TokThemeBgL(Dark: Boolean): Single;
begin
  if Dark then Result := 0.185 else Result := 0.958;
end;

function TokAccentHue(Index: Integer; Dark: Boolean): Single;
var
  I: Integer;
begin
  I := ((Index mod 6) + 6) mod 6;
  case I of
    0: Result := 256.0;
    1: Result := 300.0;
    2: Result := 357.0;
    3: Result := 58.0;
    4: Result := 152.0;
  else
    Result := 265.0;
  end;
  if not Dark then Result := Result; // hue unchanged
end;

end.