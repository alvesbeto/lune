unit luni_core_color;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/color.rs and OKLab/sRGB helpers from rune-motion/src/value.rs.
  Colour in linear sRGB with straight alpha. Authored in OKLCH, animated in OKLab. }

interface

uses
  SysUtils, Math;

type
  TColorLuni = packed record
    R, G, B, A: Single;
  end;

  TVec4f = array[0..3] of Single;
  TVec3f = array[0..2] of Single;

const
  COLOR_TRANSPARENT: TColorLuni = (R: 0.0; G: 0.0; B: 0.0; A: 0.0);
  COLOR_WHITE: TColorLuni       = (R: 1.0; G: 1.0; B: 1.0; A: 1.0);
  COLOR_BLACK: TColorLuni       = (R: 0.0; G: 0.0; B: 0.0; A: 1.0);

function SrgbDecode(C: Single): Single;
function SrgbEncode(C: Single): Single;
function LinearToOklab(R, G, B: Single): TVec3f;
function OklabToLinear(const Lab: TVec3f): TVec3f;

function LuniRgba(R, G, B, A: Single): TColorLuni;
function Oklch(L, C, H: Single): TColorLuni;
function Oklcha(L, C, H, A: Single): TColorLuni;
function OklchWide(L, C, H: Single): TColorLuni;
function OklchaWide(L, C, H, A: Single): TColorLuni;

function ColorAlpha(const C: TColorLuni; A: Single): TColorLuni;
function ColorMix(const A, B: TColorLuni; T: Single): TColorLuni;
function ColorToOklab(const C: TColorLuni): TVec4f;
function ColorFromOklab(const Lab: TVec4f): TColorLuni;
function ColorFromOklabUnclamped(const Lab: TVec4f): TColorLuni;

function ColorP3(R, G, B: Single): TColorLuni;
function ColorP3A(R, G, B, A: Single): TColorLuni;
function ColorToP3(const C: TColorLuni): TVec4f;

function ColorPremul(const C: TColorLuni; Opacity: Single): TVec4f;
function ColorPremulSrgb(const C: TColorLuni; Opacity: Single): TVec4f;
function ColorBrightness(const C: TColorLuni; Factor: Single): TColorLuni;
function ColorLuminance(const C: TColorLuni): Single;
function ColorToHex(const C: TColorLuni): string;
function ColorHex(const S: string; out C: TColorLuni): Boolean;
function ColorOver(const Top, Bottom: TVec4f): TVec4f;

implementation

function Clamp01(X: Single): Single; inline;
begin
  if X < 0.0 then Result := 0.0
  else if X > 1.0 then Result := 1.0
  else Result := X;
end;

function CbrtF(X: Single): Single; inline;
begin
  if X = 0.0 then Exit(0.0);
  if X < 0.0 then
    Result := -Power(-X, 1.0 / 3.0)
  else
    Result := Power(X, 1.0 / 3.0);
end;

function SrgbDecode(C: Single): Single;
begin
  if C <= 0.04045 then
    Result := C / 12.92
  else
    Result := Power((C + 0.055) / 1.055, 2.4);
end;

function SrgbEncode(C: Single): Single;
begin
  if C <= 0.0031308 then
    Result := C * 12.92
  else
    Result := 1.055 * Power(C, 1.0 / 2.4) - 0.055;
end;

function ExtendedSrgbDecode(C: Single): Single; inline;
begin
  if C < 0.0 then Result := -SrgbDecode(-C) else Result := SrgbDecode(C);
end;

function ExtendedSrgbEncode(C: Single): Single; inline;
begin
  if C < 0.0 then Result := -SrgbEncode(-C) else Result := SrgbEncode(C);
end;

function LinearToOklab(R, G, B: Single): TVec3f;
var
  L, M, S: Single;
begin
  L := CbrtF(0.41222147 * R + 0.53633255 * G + 0.051445995 * B);
  M := CbrtF(0.2119035 * R + 0.6806995 * G + 0.10739696 * B);
  S := CbrtF(0.08830246 * R + 0.28171885 * G + 0.6299787 * B);
  Result[0] := 0.21045426 * L + 0.7936178 * M - 0.004072047 * S;
  Result[1] := 1.9779985 * L - 2.4285922 * M + 0.4505937 * S;
  Result[2] := 0.025904037 * L + 0.78277177 * M - 0.80867577 * S;
end;

function OklabToLinear(const Lab: TVec3f): TVec3f;
var
  L, M, S: Single;
begin
  L := Lab[0] + 0.39633778 * Lab[1] + 0.21580376 * Lab[2];
  M := Lab[0] - 0.105561346 * Lab[1] - 0.06385417 * Lab[2];
  S := Lab[0] - 0.08948418 * Lab[1] - 1.2914855 * Lab[2];
  L := L * L * L;
  M := M * M * M;
  S := S * S * S;
  Result[0] := 4.0767417 * L - 3.3077116 * M + 0.23096994 * S;
  Result[1] := -1.268438 * L + 2.6097574 * M - 0.34131938 * S;
  Result[2] := -0.0041960863 * L - 0.7034186 * M + 1.7076147 * S;
end;

function LuniRgba(R, G, B, A: Single): TColorLuni;
begin
  Result.R := R;
  Result.G := G;
  Result.B := B;
  Result.A := A;
end;

function Oklch(L, C, H: Single): TColorLuni;
begin
  Result := Oklcha(L, C, H, 1.0);
end;

function Oklcha(L, C, H, A: Single): TColorLuni;
var
  S, Co: Single;
  Lab: TVec4f;
begin
  SinCos(DegToRad(H), S, Co);
  Lab[0] := L;
  Lab[1] := C * Co;
  Lab[2] := C * S;
  Lab[3] := A;
  Result := ColorFromOklab(Lab);
end;

function OklchWide(L, C, H: Single): TColorLuni;
begin
  Result := OklchaWide(L, C, H, 1.0);
end;

function OklchaWide(L, C, H, A: Single): TColorLuni;
var
  S, Co: Single;
  Lab: TVec4f;
begin
  SinCos(DegToRad(H), S, Co);
  Lab[0] := L;
  Lab[1] := C * Co;
  Lab[2] := C * S;
  Lab[3] := A;
  Result := ColorFromOklabUnclamped(Lab);
end;

function ColorAlpha(const C: TColorLuni; A: Single): TColorLuni;
begin
  Result := C;
  Result.A := A;
end;

function ColorMix(const A, B: TColorLuni; T: Single): TColorLuni;
begin
  Result.R := A.R + (B.R - A.R) * T;
  Result.G := A.G + (B.G - A.G) * T;
  Result.B := A.B + (B.B - A.B) * T;
  Result.A := A.A + (B.A - A.A) * T;
end;

function ColorToOklab(const C: TColorLuni): TVec4f;
var
  Lab3: TVec3f;
begin
  Lab3 := LinearToOklab(C.R, C.G, C.B);
  Result[0] := Lab3[0];
  Result[1] := Lab3[1];
  Result[2] := Lab3[2];
  Result[3] := C.A;
end;

function ColorFromOklab(const Lab: TVec4f): TColorLuni;
var
  Lab3, Rgb: TVec3f;
begin
  Lab3[0] := Lab[0];
  Lab3[1] := Lab[1];
  Lab3[2] := Lab[2];
  Rgb := OklabToLinear(Lab3);
  Result.R := Clamp01(Rgb[0]);
  Result.G := Clamp01(Rgb[1]);
  Result.B := Clamp01(Rgb[2]);
  Result.A := Clamp01(Lab[3]);
end;

function ColorFromOklabUnclamped(const Lab: TVec4f): TColorLuni;
var
  Lab3, Rgb: TVec3f;
begin
  Lab3[0] := Lab[0];
  Lab3[1] := Lab[1];
  Lab3[2] := Lab[2];
  Rgb := OklabToLinear(Lab3);
  Result.R := Rgb[0];
  Result.G := Rgb[1];
  Result.B := Rgb[2];
  Result.A := Clamp01(Lab[3]);
end;

function ColorP3(R, G, B: Single): TColorLuni;
begin
  Result := ColorP3A(R, G, B, 1.0);
end;

function ColorP3A(R, G, B, A: Single): TColorLuni;
var
  Lr, Lg, Lb: Single;
begin
  Lr := ExtendedSrgbDecode(R);
  Lg := ExtendedSrgbDecode(G);
  Lb := ExtendedSrgbDecode(B);
  Result.R := 1.2249402 * Lr - 0.22494018 * Lg;
  Result.G := -0.042056955 * Lr + 1.042057 * Lg;
  Result.B := -0.019637555 * Lr - 0.07863605 * Lg + 1.0982736 * Lb;
  Result.A := Clamp01(A);
end;

function ColorToP3(const C: TColorLuni): TVec4f;
var
  Pr, Pg, Pb: Single;
begin
  Pr := 0.82246196 * C.R + 0.17753804 * C.G;
  Pg := 0.0331942 * C.R + 0.9668058 * C.G;
  Pb := 0.01708263 * C.R + 0.07239744 * C.G + 0.9105199 * C.B;
  Result[0] := ExtendedSrgbEncode(Pr);
  Result[1] := ExtendedSrgbEncode(Pg);
  Result[2] := ExtendedSrgbEncode(Pb);
  Result[3] := C.A;
end;

function ColorPremul(const C: TColorLuni; Opacity: Single): TVec4f;
var
  Al: Single;
begin
  Al := C.A * Opacity;
  Result[0] := C.R * Al;
  Result[1] := C.G * Al;
  Result[2] := C.B * Al;
  Result[3] := Al;
end;

function ColorPremulSrgb(const C: TColorLuni; Opacity: Single): TVec4f;
var
  Al: Single;
begin
  Al := C.A * Opacity;
  Result[0] := SrgbEncode(C.R) * Al;
  Result[1] := SrgbEncode(C.G) * Al;
  Result[2] := SrgbEncode(C.B) * Al;
  Result[3] := Al;
end;

function ColorBrightness(const C: TColorLuni; Factor: Single): TColorLuni;
begin
  if IsNan(Factor) or IsInfinite(Factor) or (Factor = 1.0) then
    Exit(C);
  if Factor <= 0.0 then
  begin
    Result := LuniRgba(0.0, 0.0, 0.0, C.A);
    Exit;
  end;
  Result.R := SrgbDecode(Clamp01(SrgbEncode(C.R) * Factor));
  Result.G := SrgbDecode(Clamp01(SrgbEncode(C.G) * Factor));
  Result.B := SrgbDecode(Clamp01(SrgbEncode(C.B) * Factor));
  Result.A := C.A;
end;

function ColorLuminance(const C: TColorLuni): Single;
begin
  Result := 0.2126 * C.R + 0.7152 * C.G + 0.0722 * C.B;
end;

function EncByte(V: Single): Byte; inline;
var
  N: Integer;
begin
  N := Round(V * 255.0);
  if N < 0 then N := 0
  else if N > 255 then N := 255;
  Result := Byte(N);
end;

function ColorToHex(const C: TColorLuni): string;
begin
  Result := LowerCase(Format('#%.2x%.2x%.2x%.2x', [
    EncByte(SrgbEncode(C.R)),
    EncByte(SrgbEncode(C.G)),
    EncByte(SrgbEncode(C.B)),
    EncByte(C.A)
  ]));
end;

function ParseHexByte(const S: string; Idx: Integer; out V: Single): Boolean;
var
  Code, ParsedVal: Integer;
begin
  System.Val('$' + Copy(S, Idx, 2), ParsedVal, Code);
  Result := Code = 0;
  if Result then
    V := ParsedVal / 255.0;
end;

function ParseHexNibble(const S: string; Idx: Integer; out V: Single): Boolean;
var
  Code, ParsedVal: Integer;
begin
  System.Val('$' + S[Idx], ParsedVal, Code);
  Result := Code = 0;
  if Result then
    V := (ParsedVal * 17) / 255.0;
end;

function ColorHex(const S: string; out C: TColorLuni): Boolean;
var
  H: string;
  R, G, B, A: Single;
begin
  Result := False;
  C := COLOR_TRANSPARENT;
  if (Length(S) < 4) or (S[1] <> '#') then
    Exit;
  H := Copy(S, 2, MaxInt);
  case Length(H) of
    3:
      begin
        if not (ParseHexNibble(H, 1, R) and ParseHexNibble(H, 2, G) and ParseHexNibble(H, 3, B)) then
          Exit;
        A := 1.0;
      end;
    6:
      begin
        if not (ParseHexByte(H, 1, R) and ParseHexByte(H, 3, G) and ParseHexByte(H, 5, B)) then
          Exit;
        A := 1.0;
      end;
    8:
      begin
        if not (ParseHexByte(H, 1, R) and ParseHexByte(H, 3, G) and ParseHexByte(H, 5, B) and ParseHexByte(H, 7, A)) then
          Exit;
      end;
  else
    Exit;
  end;
  C.R := SrgbDecode(R);
  C.G := SrgbDecode(G);
  C.B := SrgbDecode(B);
  C.A := A;
  Result := True;
end;

function ColorOver(const Top, Bottom: TVec4f): TVec4f;
var
  K: Single;
begin
  K := 1.0 - Top[3];
  Result[0] := Top[0] + Bottom[0] * K;
  Result[1] := Top[1] + Bottom[1] * K;
  Result[2] := Top[2] + Bottom[2] * K;
  Result[3] := Top[3] + Bottom[3] * K;
end;

end.
