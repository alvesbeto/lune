unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-kit/src/controls/color_picker/hsv.rs for Luni.
  Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Math;

type
  THsv = record
    H: Single; { 0..360 }
    S: Single; { 0..1 }
    V: Single; { 0..1 }
  end;

  TSrgb3 = array[0..2] of Single;
  TSrgb8 = array[0..2] of Byte;

function ClampUnit(X: Single): Single;
function HsvNew(H, S, V: Single): THsv;
function HsvFromSrgb(R, G, B: Single): THsv;
function HsvToSrgb(const C: THsv): TSrgb3;
function HsvFromSrgb8(R, G, B: Byte): THsv;
function HsvToSrgb8(const C: THsv): TSrgb8;
function HsvFromHex(const Code: string; out OutHsv: THsv): Boolean;
function HsvToHex(const C: THsv): string;
function HsvKeepHue(const C, FromC: THsv): THsv;

implementation

function RemEuclid64(A, B: Double): Double; inline;
begin
  Result := A - Floor(A / B) * B;
end;

function ClampUnit(X: Single): Single;
begin
  if IsNan(X) then Result := 0.0
  else if X < 0.0 then Result := 0.0
  else if X > 1.0 then Result := 1.0
  else Result := X;
end;

function HsvNew(H, S, V: Single): THsv;
begin
  if IsNan(H) or IsInfinite(H) then
    Result.H := 0.0
  else
    Result.H := Single(RemEuclid64(H, 360.0));
  Result.S := ClampUnit(S);
  Result.V := ClampUnit(V);
end;

function HsvFromSrgb(R, G, B: Single): THsv;
var
  RF, GF, BF, MaxV, MinV, D, S, H: Double;
begin
  RF := ClampUnit(R);
  GF := ClampUnit(G);
  BF := ClampUnit(B);
  MaxV := Max(RF, Max(GF, BF));
  MinV := Min(RF, Min(GF, BF));
  D := MaxV - MinV;
  if MaxV > 0.0 then S := D / MaxV else S := 0.0;
  if D <= 0.0 then
    H := 0.0
  else if MaxV = RF then
    H := 60.0 * RemEuclid64((GF - BF) / D, 6.0)
  else if MaxV = GF then
    H := 60.0 * ((BF - RF) / D + 2.0)
  else
    H := 60.0 * ((RF - GF) / D + 4.0);
  Result.H := Single(H);
  Result.S := Single(S);
  Result.V := Single(MaxV);
end;

function HsvToSrgb(const C: THsv): TSrgb3;
var
  H, S, V, Chroma, X, M, RF, GF, BF: Double;
  Seg: Integer;
begin
  if IsNan(C.H) or IsInfinite(C.H) then H := 0.0
  else H := RemEuclid64(C.H, 360.0) / 60.0;
  S := ClampUnit(C.S);
  V := ClampUnit(C.V);
  Chroma := V * S;
  X := Chroma * (1.0 - Abs(RemEuclid64(H, 2.0) - 1.0));
  M := V - Chroma;
  Seg := Trunc(H);
  case Seg of
    0: begin RF := Chroma; GF := X; BF := 0.0; end;
    1: begin RF := X; GF := Chroma; BF := 0.0; end;
    2: begin RF := 0.0; GF := Chroma; BF := X; end;
    3: begin RF := 0.0; GF := X; BF := Chroma; end;
    4: begin RF := X; GF := 0.0; BF := Chroma; end;
  else
    RF := Chroma; GF := 0.0; BF := X;
  end;
  Result[0] := ClampUnit(Single(RF + M));
  Result[1] := ClampUnit(Single(GF + M));
  Result[2] := ClampUnit(Single(BF + M));
end;

function HsvFromSrgb8(R, G, B: Byte): THsv;
begin
  Result := HsvFromSrgb(R / 255.0, G / 255.0, B / 255.0);
end;

function HsvToSrgb8(const C: THsv): TSrgb8;
var
  F: TSrgb3;
begin
  F := HsvToSrgb(C);
  Result[0] := Byte(Round(F[0] * 255.0));
  Result[1] := Byte(Round(F[1] * 255.0));
  Result[2] := Byte(Round(F[2] * 255.0));
end;

function HexVal(Ch: Char): Integer; inline;
begin
  case Ch of
    '0'..'9': Result := Ord(Ch) - Ord('0');
    'a'..'f': Result := Ord(Ch) - Ord('a') + 10;
    'A'..'F': Result := Ord(Ch) - Ord('A') + 10;
  else
    Result := -1;
  end;
end;

function HsvFromHex(const Code: string; out OutHsv: THsv): Boolean;
var
  T, H: string;
  I, D0, D1: Integer;
  R, G, B: Byte;
begin
  Result := False;
  OutHsv := HsvNew(0.0, 0.0, 0.0);
  T := Trim(Code);
  if (Length(T) > 0) and (T[1] = '#') then
    H := Copy(T, 2, Length(T) - 1)
  else
    H := T;
  if (Length(H) <> 3) and (Length(H) <> 6) then Exit;
  for I := 1 to Length(H) do
    if HexVal(H[I]) < 0 then Exit;
  if Length(H) = 3 then
  begin
    R := Byte(HexVal(H[1]) * 17);
    G := Byte(HexVal(H[2]) * 17);
    B := Byte(HexVal(H[3]) * 17);
  end
  else
  begin
    D0 := HexVal(H[1]); D1 := HexVal(H[2]); R := Byte(D0 * 16 + D1);
    D0 := HexVal(H[3]); D1 := HexVal(H[4]); G := Byte(D0 * 16 + D1);
    D0 := HexVal(H[5]); D1 := HexVal(H[6]); B := Byte(D0 * 16 + D1);
  end;
  OutHsv := HsvFromSrgb8(R, G, B);
  Result := True;
end;

function HsvToHex(const C: THsv): string;
var
  RGB: TSrgb8;
begin
  RGB := HsvToSrgb8(C);
  Result := LowerCase(Format('#%.2x%.2x%.2x', [RGB[0], RGB[1], RGB[2]]));
end;

function HsvKeepHue(const C, FromC: THsv): THsv;
begin
  Result := C;
  if (C.S <= 0.0) or (C.V <= 0.0) then
    Result.H := FromC.H;
  if C.V <= 0.0 then
    Result.S := FromC.S;
end;

end.
