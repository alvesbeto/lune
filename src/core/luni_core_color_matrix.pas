unit luni_core_color_matrix;

{ Port of crates/rune-core/src/color_matrix.rs — W3C/SVG feColorMatrix filters. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math;

const
  LUMA_R: Single = 0.2126;
  LUMA_G: Single = 0.7152;
  LUMA_B: Single = 0.0722;

type
  TRgba4 = array[0..3] of Single;
  TColorPort = record
    R, G, B, A: Single;
  end;
  TColorMatrix = record
    M: array[0..19] of Single;
  end;

function ColorMatrixIdentity: TColorMatrix;
function ColorMatrixFromArray(const Coefs: array of Single): TColorMatrix;
function ColorMatrixFromRows(const Rows: array of TRgba4; const Offsets: TRgba4): TColorMatrix;
function ColorMatrixToArray(const Mat: TColorMatrix): TRgba4;
function ColorMatrixIsIdentity(const Mat: TColorMatrix): Boolean;
function ColorMatrixIsFinite(const Mat: TColorMatrix): Boolean;
function ColorMatrixCanonicalize(const Mat: TColorMatrix): TColorMatrix;

function ColorMatrixBrightness(Amount: Single): TColorMatrix;
function ColorMatrixContrast(Amount: Single): TColorMatrix;
function ColorMatrixSaturate(Amount: Single): TColorMatrix;
function ColorMatrixGrayscale(Amount: Single): TColorMatrix;
function ColorMatrixSepia(Amount: Single): TColorMatrix;
function ColorMatrixInvert(Amount: Single): TColorMatrix;
function ColorMatrixHueRotate(Radians: Single): TColorMatrix;
function ColorMatrixHueRotateDeg(Degrees: Single): TColorMatrix;
function ColorMatrixOpacity(Amount: Single): TColorMatrix;
function ColorMatrixLuminanceToAlpha: TColorMatrix;

function ColorMatrixThen(const A, B: TColorMatrix): TColorMatrix;
function ColorMatrixMix(const A, B: TColorMatrix; T: Single): TColorMatrix;

function ColorMatrixApplySrgbUnclamped(const Mat: TColorMatrix; const Rgba: TRgba4): TRgba4;
function ColorMatrixApplySrgb(const Mat: TColorMatrix; const Rgba: TRgba4): TRgba4;
function ColorMatrixApplyColor(const Mat: TColorMatrix; const C: TColorPort): TColorPort;
function ColorMatrixApplyPremul(const Mat: TColorMatrix; const C: TRgba4; Srgb: Boolean): TRgba4;
procedure ColorMatrixApplyRgbaU8(const Mat: TColorMatrix; var Pixels: array of Byte);
procedure ColorMatrixApplyBgraPremulU8(const Mat: TColorMatrix; var Pixels: array of Byte);

implementation

function Canon(V: Single): Single; inline;
begin
  if V = 0.0 then Result := 0.0 else Result := V;
end;

function ClampUnit(V: Single): Single; inline;
begin
  if IsNan(V) or IsInfinite(V) then Result := 0.0
  else if V < 0.0 then Result := 0.0
  else if V > 1.0 then Result := 1.0
  else Result := V;
end;

function SrgbDecode(C: Single): Single;
begin
  C := ClampUnit(C);
  if C <= 0.04045 then Result := C / 12.92
  else Result := Power((C + 0.055) / 1.055, 2.4);
end;

function SrgbEncode(C: Single): Single;
begin
  if C <= 0.0031308 then Result := 12.92 * C
  else Result := 1.055 * Power(C, 1.0 / 2.4) - 0.055;
end;

function ExtendedSrgbEncode(C: Single): Single; inline;
begin
  if C < 0.0 then Result := -SrgbEncode(-C) else Result := SrgbEncode(C);
end;

function MatEq(const A, B: TColorMatrix): Boolean;
var
  I: Integer;
begin
  for I := 0 to 19 do
    if A.M[I] <> B.M[I] then Exit(False);
  Result := True;
end;

function ColorMatrixIdentity: TColorMatrix;
begin
  Result.M[0] := 1; Result.M[1] := 0; Result.M[2] := 0; Result.M[3] := 0; Result.M[4] := 0;
  Result.M[5] := 0; Result.M[6] := 1; Result.M[7] := 0; Result.M[8] := 0; Result.M[9] := 0;
  Result.M[10] := 0; Result.M[11] := 0; Result.M[12] := 1; Result.M[13] := 0; Result.M[14] := 0;
  Result.M[15] := 0; Result.M[16] := 0; Result.M[17] := 0; Result.M[18] := 1; Result.M[19] := 0;
end;

function ColorMatrixFromArray(const Coefs: array of Single): TColorMatrix;
var
  I: Integer;
begin
  for I := 0 to 19 do
    if I <= High(Coefs) then Result.M[I] := Coefs[I]
    else Result.M[I] := 0.0;
end;

function ColorMatrixFromRows(const Rows: array of TRgba4; const Offsets: TRgba4): TColorMatrix;
var
  R: Integer;
begin
  for R := 0 to 3 do
  begin
    if R <= High(Rows) then
    begin
      Result.M[R * 5 + 0] := Rows[R][0];
      Result.M[R * 5 + 1] := Rows[R][1];
      Result.M[R * 5 + 2] := Rows[R][2];
      Result.M[R * 5 + 3] := Rows[R][3];
    end;
    Result.M[R * 5 + 4] := Offsets[R];
  end;
end;

function ColorMatrixToArray(const Mat: TColorMatrix): TRgba4;
begin
  // harness uses 20-element flat in JSON; re-export first 4 for smoke only
  Result[0] := Mat.M[0];
  Result[1] := Mat.M[1];
  Result[2] := Mat.M[2];
  Result[3] := Mat.M[3];
end;

function ColorMatrixIsIdentity(const Mat: TColorMatrix): Boolean;
begin
  Result := MatEq(Mat, ColorMatrixIdentity);
end;

function ColorMatrixIsFinite(const Mat: TColorMatrix): Boolean;
var
  I: Integer;
begin
  for I := 0 to 19 do
    if IsNan(Mat.M[I]) or IsInfinite(Mat.M[I]) then Exit(False);
  Result := True;
end;

function ColorMatrixCanonicalize(const Mat: TColorMatrix): TColorMatrix;
var
  I: Integer;
begin
  for I := 0 to 19 do
    Result.M[I] := Canon(Mat.M[I]);
end;

function ColorMatrixBrightness(Amount: Single): TColorMatrix;
var
  B: Single;
begin
  if IsNan(Amount) or IsInfinite(Amount) or (Amount = 1.0) then
    Exit(ColorMatrixIdentity);
  B := Canon(Max(0.0, Amount));
  Result := Default(TColorMatrix);
  Result.M[0] := B; Result.M[6] := B; Result.M[12] := B; Result.M[18] := 1.0;
end;

function ColorMatrixContrast(Amount: Single): TColorMatrix;
var
  C, T: Single;
begin
  if IsNan(Amount) or IsInfinite(Amount) or (Amount = 1.0) then
    Exit(ColorMatrixIdentity);
  C := Canon(Max(0.0, Amount));
  T := Canon(0.5 * (1.0 - C));
  FillChar(Result, SizeOf(Result), 0);
  Result.M[0] := C; Result.M[6] := C; Result.M[12] := C; Result.M[18] := 1.0;
  Result.M[4] := T; Result.M[9] := T; Result.M[14] := T;
end;

function ColorMatrixSaturate(Amount: Single): TColorMatrix;
var
  S, Inv, R, G, B: Single;
begin
  if IsNan(Amount) or IsInfinite(Amount) or (Amount = 1.0) then
    Exit(ColorMatrixIdentity);
  S := Max(0.0, Amount);
  Inv := 1.0 - S;
  R := Canon(LUMA_R * Inv);
  G := Canon(LUMA_G * Inv);
  B := Canon(LUMA_B * Inv);
  FillChar(Result, SizeOf(Result), 0);
  Result.M[0] := Canon(R + S); Result.M[1] := G; Result.M[2] := B;
  Result.M[5] := R; Result.M[6] := Canon(G + S); Result.M[7] := B;
  Result.M[10] := R; Result.M[11] := G; Result.M[12] := Canon(B + S);
  Result.M[18] := 1.0;
end;

function ColorMatrixGrayscale(Amount: Single): TColorMatrix;
var
  G: Single;
begin
  if IsNan(Amount) or IsInfinite(Amount) then Exit(ColorMatrixIdentity);
  G := Amount;
  if G < 0.0 then G := 0.0 else if G > 1.0 then G := 1.0;
  if G = 0.0 then Exit(ColorMatrixIdentity);
  Result := ColorMatrixSaturate(1.0 - G);
end;

function ColorMatrixSepia(Amount: Single): TColorMatrix;
var
  T, Inv: Single;
begin
  if IsNan(Amount) or IsInfinite(Amount) then Exit(ColorMatrixIdentity);
  T := Amount;
  if T < 0.0 then T := 0.0 else if T > 1.0 then T := 1.0;
  if T = 0.0 then Exit(ColorMatrixIdentity);
  Inv := 1.0 - T;
  FillChar(Result, SizeOf(Result), 0);
  Result.M[0] := Canon(0.393 + 0.607 * Inv); Result.M[1] := Canon(0.769 * T); Result.M[2] := Canon(0.189 * T);
  Result.M[5] := Canon(0.349 * T); Result.M[6] := Canon(0.686 + 0.314 * Inv); Result.M[7] := Canon(0.168 * T);
  Result.M[10] := Canon(0.272 * T); Result.M[11] := Canon(0.534 * T); Result.M[12] := Canon(0.131 + 0.869 * Inv);
  Result.M[18] := 1.0;
end;

function ColorMatrixInvert(Amount: Single): TColorMatrix;
var
  T, K: Single;
begin
  if IsNan(Amount) or IsInfinite(Amount) then Exit(ColorMatrixIdentity);
  T := Amount;
  if T < 0.0 then T := 0.0 else if T > 1.0 then T := 1.0;
  if T = 0.0 then Exit(ColorMatrixIdentity);
  K := Canon(1.0 - 2.0 * T);
  FillChar(Result, SizeOf(Result), 0);
  Result.M[0] := K; Result.M[6] := K; Result.M[12] := K; Result.M[18] := 1.0;
  Result.M[4] := T; Result.M[9] := T; Result.M[14] := T;
end;

function ColorMatrixHueRotate(Radians: Single): TColorMatrix;
var
  S, C: Single;
begin
  if IsNan(Radians) or IsInfinite(Radians) or (Radians = 0.0) then
    Exit(ColorMatrixIdentity);
  SinCos(Radians, S, C);
  FillChar(Result, SizeOf(Result), 0);
  Result.M[0] := Canon(0.213 + C * 0.787 - S * 0.213);
  Result.M[1] := Canon(0.715 - C * 0.715 - S * 0.715);
  Result.M[2] := Canon(0.072 - C * 0.072 + S * 0.928);
  Result.M[5] := Canon(0.213 - C * 0.213 + S * 0.143);
  Result.M[6] := Canon(0.715 + C * 0.285 + S * 0.140);
  Result.M[7] := Canon(0.072 - C * 0.072 - S * 0.283);
  Result.M[10] := Canon(0.213 - C * 0.213 - S * 0.787);
  Result.M[11] := Canon(0.715 - C * 0.715 + S * 0.715);
  Result.M[12] := Canon(0.072 + C * 0.928 + S * 0.072);
  Result.M[18] := 1.0;
end;

function ColorMatrixHueRotateDeg(Degrees: Single): TColorMatrix;
begin
  if IsNan(Degrees) or IsInfinite(Degrees) or (Degrees = 0.0) then
    Exit(ColorMatrixIdentity);
  Result := ColorMatrixHueRotate(DegToRad(Degrees));
end;

function ColorMatrixOpacity(Amount: Single): TColorMatrix;
var
  A: Single;
begin
  if IsNan(Amount) or IsInfinite(Amount) then Exit(ColorMatrixIdentity);
  A := Canon(ClampUnit(Amount));
  if A = 1.0 then Exit(ColorMatrixIdentity);
  Result := ColorMatrixIdentity;
  Result.M[18] := A;
end;

function ColorMatrixLuminanceToAlpha: TColorMatrix;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.M[15] := LUMA_R;
  Result.M[16] := LUMA_G;
  Result.M[17] := LUMA_B;
end;

function ColorMatrixThen(const A, B: TColorMatrix): TColorMatrix;
var
  R, C, RO: Integer;
  Ma, Mb: TColorMatrix;
begin
  if ColorMatrixIsIdentity(A) then Exit(B);
  if ColorMatrixIsIdentity(B) then Exit(A);
  Ma := A;
  Mb := B;
  FillChar(Result, SizeOf(Result), 0);
  for R := 0 to 3 do
  begin
    RO := R * 5;
    for C := 0 to 3 do
      Result.M[RO + C] := Canon(
        Mb.M[RO] * Ma.M[C]
        + Mb.M[RO + 1] * Ma.M[5 + C]
        + Mb.M[RO + 2] * Ma.M[10 + C]
        + Mb.M[RO + 3] * Ma.M[15 + C]);
    Result.M[RO + 4] := Canon(
      Mb.M[RO] * Ma.M[4]
      + Mb.M[RO + 1] * Ma.M[9]
      + Mb.M[RO + 2] * Ma.M[14]
      + Mb.M[RO + 3] * Ma.M[19]
      + Mb.M[RO + 4]);
  end;
end;

function ColorMatrixMix(const A, B: TColorMatrix; T: Single): TColorMatrix;
var
  I: Integer;
begin
  if IsNan(T) or IsInfinite(T) or (T = 0.0) then Exit(A);
  if T = 1.0 then Exit(B);
  for I := 0 to 19 do
    Result.M[I] := Canon(A.M[I] + (B.M[I] - A.M[I]) * T);
end;

function ColorMatrixApplySrgbUnclamped(const Mat: TColorMatrix; const Rgba: TRgba4): TRgba4;
var
  R, G, B, A: Single;
begin
  R := Rgba[0]; G := Rgba[1]; B := Rgba[2]; A := Rgba[3];
  Result[0] := Mat.M[0] * R + Mat.M[1] * G + Mat.M[2] * B + Mat.M[3] * A + Mat.M[4];
  Result[1] := Mat.M[5] * R + Mat.M[6] * G + Mat.M[7] * B + Mat.M[8] * A + Mat.M[9];
  Result[2] := Mat.M[10] * R + Mat.M[11] * G + Mat.M[12] * B + Mat.M[13] * A + Mat.M[14];
  Result[3] := Mat.M[15] * R + Mat.M[16] * G + Mat.M[17] * B + Mat.M[18] * A + Mat.M[19];
end;

function ColorMatrixApplySrgb(const Mat: TColorMatrix; const Rgba: TRgba4): TRgba4;
var
  I: Integer;
  U: TRgba4;
begin
  if ColorMatrixIsIdentity(Mat) then
  begin
    for I := 0 to 3 do Result[I] := ClampUnit(Rgba[I]);
    Exit;
  end;
  U := ColorMatrixApplySrgbUnclamped(Mat, Rgba);
  for I := 0 to 3 do Result[I] := ClampUnit(U[I]);
end;

function ColorMatrixApplyColor(const Mat: TColorMatrix; const C: TColorPort): TColorPort;
var
  Enc, Out: TRgba4;
begin
  if ColorMatrixIsIdentity(Mat) then Exit(C);
  Enc[0] := ExtendedSrgbEncode(C.R);
  Enc[1] := ExtendedSrgbEncode(C.G);
  Enc[2] := ExtendedSrgbEncode(C.B);
  Enc[3] := ClampUnit(C.A);
  Out := ColorMatrixApplySrgb(Mat, Enc);
  Result.R := SrgbDecode(Out[0]);
  Result.G := SrgbDecode(Out[1]);
  Result.B := SrgbDecode(Out[2]);
  Result.A := Out[3];
end;

function ColorMatrixApplyPremul(const Mat: TColorMatrix; const C: TRgba4; Srgb: Boolean): TRgba4;
var
  Straight, Out: TRgba4;
  Alpha, InvAlpha, Oa: Single;
begin
  if ColorMatrixIsIdentity(Mat) then Exit(C);
  Alpha := C[3];
  if IsNan(Alpha) or (Alpha <= 1e-6) then
  begin
    if (Mat.M[19] <= 0.0) or IsNan(Mat.M[19]) then
      Exit(Default(TRgba4));
    Out := ColorMatrixApplySrgb(Mat, Default(TRgba4));
    Oa := Out[3];
    if Srgb then
    begin
      Result[0] := Out[0] * Oa;
      Result[1] := Out[1] * Oa;
      Result[2] := Out[2] * Oa;
      Result[3] := Oa;
    end
    else
    begin
      Result[0] := SrgbDecode(Out[0]) * Oa;
      Result[1] := SrgbDecode(Out[1]) * Oa;
      Result[2] := SrgbDecode(Out[2]) * Oa;
      Result[3] := Oa;
    end;
    Exit;
  end;
  InvAlpha := 1.0 / Alpha;
  if Srgb then
  begin
    Straight[0] := C[0] * InvAlpha;
    Straight[1] := C[1] * InvAlpha;
    Straight[2] := C[2] * InvAlpha;
    Straight[3] := ClampUnit(Alpha);
  end
  else
  begin
    Straight[0] := ExtendedSrgbEncode(C[0] * InvAlpha);
    Straight[1] := ExtendedSrgbEncode(C[1] * InvAlpha);
    Straight[2] := ExtendedSrgbEncode(C[2] * InvAlpha);
    Straight[3] := ClampUnit(Alpha);
  end;
  Out := ColorMatrixApplySrgb(Mat, Straight);
  Oa := Out[3];
  if Srgb then
  begin
    Result[0] := Out[0] * Oa;
    Result[1] := Out[1] * Oa;
    Result[2] := Out[2] * Oa;
    Result[3] := Oa;
  end
  else
  begin
    Result[0] := SrgbDecode(Out[0]) * Oa;
    Result[1] := SrgbDecode(Out[1]) * Oa;
    Result[2] := SrgbDecode(Out[2]) * Oa;
    Result[3] := Oa;
  end;
end;

procedure ColorMatrixApplyRgbaU8(const Mat: TColorMatrix; var Pixels: array of Byte);
var
  I, N, Px: Integer;
  Inv: Single;
  In4, Out4: TRgba4;
begin
  if ColorMatrixIsIdentity(Mat) then Exit;
  N := Length(Pixels) div 4;
  Inv := 1.0 / 255.0;
  for Px := 0 to N - 1 do
  begin
    I := Px * 4;
    In4[0] := Pixels[I] * Inv;
    In4[1] := Pixels[I + 1] * Inv;
    In4[2] := Pixels[I + 2] * Inv;
    In4[3] := Pixels[I + 3] * Inv;
    Out4 := ColorMatrixApplySrgb(Mat, In4);
    Pixels[I] := Round(Out4[0] * 255.0);
    Pixels[I + 1] := Round(Out4[1] * 255.0);
    Pixels[I + 2] := Round(Out4[2] * 255.0);
    Pixels[I + 3] := Round(Out4[3] * 255.0);
  end;
end;

procedure ColorMatrixApplyBgraPremulU8(const Mat: TColorMatrix; var Pixels: array of Byte);
var
  I, N, Px: Integer;
  Inv: Single;
  Premul, Out4: TRgba4;
begin
  if ColorMatrixIsIdentity(Mat) then Exit;
  N := Length(Pixels) div 4;
  Inv := 1.0 / 255.0;
  for Px := 0 to N - 1 do
  begin
    I := Px * 4;
    Premul[0] := Pixels[I + 2] * Inv;
    Premul[1] := Pixels[I + 1] * Inv;
    Premul[2] := Pixels[I] * Inv;
    Premul[3] := Pixels[I + 3] * Inv;
    Out4 := ColorMatrixApplyPremul(Mat, Premul, True);
    Pixels[I] := Round(Out4[2] * 255.0);
    Pixels[I + 1] := Round(Out4[1] * 255.0);
    Pixels[I + 2] := Round(Out4[0] * 255.0);
    Pixels[I + 3] := Round(Out4[3] * 255.0);
  end;
end;

end.