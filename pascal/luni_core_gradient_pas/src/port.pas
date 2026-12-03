unit port;

{$mode objfpc}{$H+}

{ Differential port of crates/rune-core/src/gradient.rs for Luni.
  Multi-stop CSS linear gradients with premultiplied linear or sRGB interpolation. }

interface

uses
  SysUtils, Math;

const
  MAX_GRADIENT_STOPS = 16;

type
  TGradColor = packed record
    R, G, B, A: Single;
  end;

  TGradStop = record
    T: Single;
    Color: TGradColor;
  end;

  TGradVec4 = array[0..3] of Single;

  TLuniGradient = record
    Angle: Single;
    Stops: array of TGradStop;
  end;

function GradientEmpty: TLuniGradient;
function GradientLinear(AngleRad: Single; const Stops: array of TGradStop): TLuniGradient;
function GradientLinearDeg(Degrees: Single; const Stops: array of TGradStop): TLuniGradient;
function GradientVertical(const Top, Bottom: TGradColor): TLuniGradient;
function GradientHorizontal(const Left, Right: TGradColor): TLuniGradient;
function GradientIsEmpty(const G: TLuniGradient): Boolean;
procedure GradientMirrorX(var G: TLuniGradient);
function GradientSample(const G: TLuniGradient; T: Single; AsSrgb: Boolean): TGradVec4;
function GradientSampleBox(const G: TLuniGradient; PX, PY, BX, BY, BW, BH: Single;
  AsSrgb: Boolean): TGradVec4;

implementation

function NormZero(V: Single): Single; inline;
begin
  if V = 0.0 then Result := 0.0 else Result := V;
end;

function Clamp01(V: Single): Single; inline;
begin
  if V < 0.0 then Result := 0.0
  else if V > 1.0 then Result := 1.0
  else Result := V;
end;

function SrgbEncodeCh(V: Single): Single; inline;
begin
  V := Clamp01(V);
  if V <= 0.0031308 then
    Result := V * 12.92
  else
    Result := 1.055 * Power(V, 1.0 / 2.4) - 0.055;
end;

function PremulColor(const C: TGradColor; AsSrgb: Boolean): TGradVec4;
var
  A: Single;
begin
  A := Clamp01(C.A);
  if AsSrgb then
  begin
    Result[0] := SrgbEncodeCh(C.R) * A;
    Result[1] := SrgbEncodeCh(C.G) * A;
    Result[2] := SrgbEncodeCh(C.B) * A;
    Result[3] := A;
  end
  else
  begin
    Result[0] := C.R * A;
    Result[1] := C.G * A;
    Result[2] := C.B * A;
    Result[3] := A;
  end;
end;

function GradientEmpty: TLuniGradient;
begin
  Result.Angle := 0.0;
  SetLength(Result.Stops, 0);
end;

function GradientLinear(AngleRad: Single; const Stops: array of TGradStop): TLuniGradient;
var
  I, J, Count: Integer;
  Tmp: TGradStop;
  Norm: array of TGradStop;
begin
  if IsNan(AngleRad) or IsInfinite(AngleRad) then
    Exit(GradientEmpty);

  SetLength(Norm, Length(Stops));
  Count := 0;
  for I := 0 to High(Stops) do
  begin
    if IsNan(Stops[I].T) or IsInfinite(Stops[I].T) then Continue;
    Norm[Count].T := NormZero(Clamp01(Stops[I].T));
    Norm[Count].Color := Stops[I].Color;
    Inc(Count);
  end;

  if Count = 0 then
    Exit(GradientEmpty);

  { Stable insertion sort ascending by T }
  for I := 1 to Count - 1 do
  begin
    Tmp := Norm[I];
    J := I - 1;
    while (J >= 0) and (Norm[J].T > Tmp.T) do
    begin
      Norm[J + 1] := Norm[J];
      Dec(J);
    end;
    Norm[J + 1] := Tmp;
  end;

  if Count > MAX_GRADIENT_STOPS then
    Count := MAX_GRADIENT_STOPS;

  if Count = 1 then
  begin
    SetLength(Result.Stops, 2);
    Result.Stops[0].T := 0.0;
    Result.Stops[0].Color := Norm[0].Color;
    Result.Stops[1].T := 1.0;
    Result.Stops[1].Color := Norm[0].Color;
  end
  else
  begin
    SetLength(Result.Stops, Count);
    for I := 0 to Count - 1 do
      Result.Stops[I] := Norm[I];
  end;
  Result.Angle := NormZero(AngleRad);
end;

function GradientLinearDeg(Degrees: Single; const Stops: array of TGradStop): TLuniGradient;
begin
  Result := GradientLinear(Degrees * (Pi / 180.0), Stops);
end;

function GradientVertical(const Top, Bottom: TGradColor): TLuniGradient;
var
  S: array[0..1] of TGradStop;
begin
  S[0].T := 0.0; S[0].Color := Top;
  S[1].T := 1.0; S[1].Color := Bottom;
  Result := GradientLinear(Pi, S);
end;

function GradientHorizontal(const Left, Right: TGradColor): TLuniGradient;
var
  S: array[0..1] of TGradStop;
begin
  S[0].T := 0.0; S[0].Color := Left;
  S[1].T := 1.0; S[1].Color := Right;
  Result := GradientLinear(Pi * 0.5, S);
end;

function GradientIsEmpty(const G: TLuniGradient): Boolean;
begin
  Result := Length(G.Stops) = 0;
end;

procedure GradientMirrorX(var G: TLuniGradient);
begin
  G.Angle := NormZero(-G.Angle);
end;

function GradientSample(const G: TLuniGradient; T: Single; AsSrgb: Boolean): TGradVec4;
var
  N, I, K: Integer;
  TClamped, U, T0, T1: Single;
  A, B: TGradVec4;
begin
  N := Length(G.Stops);
  if N = 0 then
  begin
    Result[0] := 0.0; Result[1] := 0.0; Result[2] := 0.0; Result[3] := 0.0;
    Exit;
  end;
  TClamped := Clamp01(T);
  if TClamped <= G.Stops[0].T then
    Exit(PremulColor(G.Stops[0].Color, AsSrgb));

  for I := 0 to N - 2 do
  begin
    T0 := G.Stops[I].T;
    T1 := G.Stops[I + 1].T;
    if TClamped <= T1 then
    begin
      if T1 <= T0 + 1e-6 then
        Exit(PremulColor(G.Stops[I + 1].Color, AsSrgb));
      U := Clamp01((TClamped - T0) / (T1 - T0));
      A := PremulColor(G.Stops[I].Color, AsSrgb);
      B := PremulColor(G.Stops[I + 1].Color, AsSrgb);
      for K := 0 to 3 do
        Result[K] := A[K] + (B[K] - A[K]) * U;
      Exit;
    end;
  end;
  Result := PremulColor(G.Stops[N - 1].Color, AsSrgb);
end;

function GradientSampleBox(const G: TLuniGradient; PX, PY, BX, BY, BW, BH: Single;
  AsSrgb: Boolean): TGradVec4;
var
  S, C, DX, DY, Span, CX, CY, T: Single;
begin
  if Length(G.Stops) = 0 then
  begin
    Result[0] := 0.0; Result[1] := 0.0; Result[2] := 0.0; Result[3] := 0.0;
    Exit;
  end;
  S := Sin(G.Angle);
  C := Cos(G.Angle);
  DX := S;
  DY := -C;
  Span := Max(1e-3, Abs(DX) * BW + Abs(DY) * BH);
  CX := BX + BW * 0.5;
  CY := BY + BH * 0.5;
  T := 0.5 + ((PX - CX) * DX + (PY - CY) * DY) / Span;
  Result := GradientSample(G, T, AsSrgb);
end;

end.
