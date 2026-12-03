unit luni_ref;

{$mode objfpc}{$H+}

{ Scalar CPU reference renderer (luni_ref) ported from crates/rune-ref + shaders/shader.wgsl.
  Rasterizes 128-byte TLuniInstance streams into RGBA8 buffers and PNG/PPM files with
  antialiased rounded-rect SDFs, borders, FreeType R8 atlas glyphs, and RGBA images. }

interface

uses
  SysUtils, Classes, Math,
  luni_core_color, luni_image_place, luni_image, luni_text, luni_render_types;

type
  TLuniFramebuffer = record
    Width: Integer;
    Height: Integer;
    Pixels: array of Byte; { RGBA8 straight/sRGB }
  end;

function CreateFramebuffer(W, H: Integer): TLuniFramebuffer;
procedure RasterizeInstances(var FB: TLuniFramebuffer; const Instances: TLuniInstanceArray);
procedure RasterizeInstancesWithAtlases(var FB: TLuniFramebuffer; const Instances: TLuniInstanceArray;
  TextSys: TLuniTextSystem; ImgAtlas: TLuniImageAtlas);
procedure SaveFramebufferPPM(const FB: TLuniFramebuffer; const FilePath: string);
function SaveFramebufferAuto(const FB: TLuniFramebuffer; const FilePath: string): Boolean;
function GlyphRowBits(CodePoint: LongWord; Row: Integer): Byte;

implementation

{ Compact 8x8 ASCII bitmap font fallback for bare environments without FreeType }
function GlyphRowBits(CodePoint: LongWord; Row: Integer): Byte;
begin
  if (Row < 0) or (Row > 7) then Exit(0);
  case CodePoint of
    Ord(' '): Result := 0;
    Ord('L'): case Row of 0..5: Result := $60; 6: Result := $7E; else Result := 0; end;
    Ord('i'): case Row of 0: Result := $18; 1: Result := $00; 2..5: Result := $18; 6: Result := $1C; else Result := 0; end;
    Ord('g'): case Row of 2: Result := $3C; 3,4: Result := $66; 5: Result := $3E; 6: Result := $06; 7: Result := $3C; else Result := 0; end;
    Ord('h'): case Row of 0,1: Result := $60; 2: Result := $7C; 3..6: Result := $66; else Result := 0; end;
    Ord('t'): case Row of 0: Result := $18; 1: Result := $7E; 2..5: Result := $18; 6: Result := $1C; else Result := 0; end;
    Ord('s'): case Row of 2: Result := $3E; 3: Result := $60; 4: Result := $3C; 5: Result := $06; 6: Result := $7C; else Result := 0; end;
    Ord('o'): case Row of 2,6: Result := $3C; 3..5: Result := $66; else Result := 0; end;
    Ord('n'): case Row of 2: Result := $7C; 3..6: Result := $66; else Result := 0; end;
    Ord('f'): case Row of 0: Result := $1C; 1: Result := $30; 2: Result := $7C; 3..6: Result := $30; else Result := 0; end;
  else
    if (CodePoint >= Ord('A')) and (CodePoint <= Ord('Z')) then
    begin
      case Row of 0, 6: Result := $3C; 1..5: Result := $66; else Result := 0; end;
    end
    else if (CodePoint >= Ord('a')) and (CodePoint <= Ord('z')) then
    begin
      case Row of 2, 6: Result := $3C; 3..5: Result := $42; else Result := 0; end;
    end
    else if (CodePoint >= Ord('0')) and (CodePoint <= Ord('9')) then
    begin
      case Row of 0, 6: Result := $3C; 1..5: Result := $66; else Result := 0; end;
    end
    else if (Row >= 1) and (Row <= 6) then
      Result := $3C
    else
      Result := 0;
  end;
end;

function CreateFramebuffer(W, H: Integer): TLuniFramebuffer;
begin
  Result.Width := W;
  Result.Height := H;
  SetLength(Result.Pixels, W * H * 4);
  if Length(Result.Pixels) > 0 then
    FillChar(Result.Pixels[0], Length(Result.Pixels), 0);
end;

function Clamp01(X: Single): Single;
begin
  if X < 0.0 then Result := 0.0
  else if X > 1.0 then Result := 1.0
  else Result := X;
end;

function SmoothStep(Edge0, Edge1, X: Single): Single; inline;
var
  T: Single;
begin
  T := Clamp01((X - Edge0) / (Edge1 - Edge0));
  Result := T * T * (3.0 - 2.0 * T);
end;

function RoundedRectSDF(PX, PY, HalfW, HalfH, R: Single): Single; inline;
var
  QX, QY, MaxQ, LenQ: Single;
begin
  QX := Abs(PX) - HalfW + R;
  QY := Abs(PY) - HalfH + R;
  if QX > QY then MaxQ := QX else MaxQ := QY;
  if MaxQ > 0.0 then MaxQ := 0.0;
  if QX < 0.0 then QX := 0.0;
  if QY < 0.0 then QY := 0.0;
  LenQ := Sqrt(QX * QX + QY * QY);
  Result := LenQ + MaxQ - R;
end;

function ToByte(V: Single): Byte; inline;
var
  N: Integer;
begin
  N := Round(Clamp01(V) * 255.0);
  if N < 0 then N := 0 else if N > 255 then N := 255;
  Result := Byte(N);
end;

procedure BlendPixel(var FB: TLuniFramebuffer; X, Y: Integer; SR, SG, SB, SA: Single); inline;
var
  Idx: Integer;
  DR, DG, DB, DA, InvA: Single;
  OutR, OutG, OutB, OutA: Single;
begin
  if SA <= 0.0001 then Exit;
  Idx := (Y * FB.Width + X) * 4;
  DR := SrgbDecode(FB.Pixels[Idx] / 255.0);
  DG := SrgbDecode(FB.Pixels[Idx + 1] / 255.0);
  DB := SrgbDecode(FB.Pixels[Idx + 2] / 255.0);
  DA := FB.Pixels[Idx + 3] / 255.0;
  InvA := 1.0 - SA;
  OutR := SR + DR * DA * InvA;
  OutG := SG + DG * DA * InvA;
  OutB := SB + DB * DA * InvA;
  OutA := SA + DA * InvA;
  if OutA > 0.0001 then
  begin
    FB.Pixels[Idx]     := ToByte(SrgbEncode(OutR / OutA));
    FB.Pixels[Idx + 1] := ToByte(SrgbEncode(OutG / OutA));
    FB.Pixels[Idx + 2] := ToByte(SrgbEncode(OutB / OutA));
    FB.Pixels[Idx + 3] := ToByte(OutA);
  end;
end;

procedure RasterizeRectOrGradient(var FB: TLuniFramebuffer; const Inst: TLuniInstance; IsGradient: Boolean);
var
  X0, Y0, X1, Y1, X, Y: Integer;
  RX, RY, RW, RH, CX, CY, HalfW, HalfH, R, RadLim, TFrac: Single;
  D, Cov, BorderW, BorderCov, FillCov, FR, FG, FBb, FA, SR, SG, SB, SA: Single;
begin
  RX := Inst.Rect[0]; RY := Inst.Rect[1]; RW := Inst.Rect[2]; RH := Inst.Rect[3];
  if (RW <= 0.0) or (RH <= 0.0) then Exit;

  X0 := Max(0, Floor(Max(RX - 1.0, Inst.Clip[0])));
  Y0 := Max(0, Floor(Max(RY - 1.0, Inst.Clip[1])));
  X1 := Min(FB.Width - 1, Ceil(Min(RX + RW + 1.0, Inst.Clip[2])));
  Y1 := Min(FB.Height - 1, Ceil(Min(RY + RH + 1.0, Inst.Clip[3])));

  HalfW := RW * 0.5;
  HalfH := RH * 0.5;
  CX := RX + HalfW;
  CY := RY + HalfH;
  RadLim := Min(HalfW, HalfH);
  R := Min(Inst.Radii[0], RadLim);
  BorderW := Inst.Params[0];

  for Y := Y0 to Y1 do
  begin
    if IsGradient then
      TFrac := Clamp01(((Y + 0.5) - RY) / Max(RH, 1.0))
    else
      TFrac := 0.0;
    FR := Inst.Fill[0] + (Inst.Uv[0] - Inst.Fill[0]) * TFrac;
    FG := Inst.Fill[1] + (Inst.Uv[1] - Inst.Fill[1]) * TFrac;
    FBb := Inst.Fill[2] + (Inst.Uv[2] - Inst.Fill[2]) * TFrac;
    FA := Inst.Fill[3] + (Inst.Uv[3] - Inst.Fill[3]) * TFrac;
    for X := X0 to X1 do
    begin
      D := RoundedRectSDF((X + 0.5) - CX, (Y + 0.5) - CY, HalfW, HalfH, R);
      Cov := 1.0 - SmoothStep(-0.5, 0.5, D);
      if Cov <= 0.001 then Continue;

      if (BorderW > 0.0) and (Inst.Border[3] > 0.0) then
      begin
        BorderCov := SmoothStep(-BorderW - 0.5, -BorderW + 0.5, D) * Cov;
        FillCov := Cov - BorderCov;
        SR := FR * FillCov + Inst.Border[0] * BorderCov;
        SG := FG * FillCov + Inst.Border[1] * BorderCov;
        SB := FBb * FillCov + Inst.Border[2] * BorderCov;
        SA := FA * FillCov + Inst.Border[3] * BorderCov;
      end
      else
      begin
        SR := FR * Cov;
        SG := FG * Cov;
        SB := FBb * Cov;
        SA := FA * Cov;
      end;
      BlendPixel(FB, X, Y, SR, SG, SB, SA);
    end;
  end;
end;

function ErfApprox(X: Single): Single; inline;
var
  S, A, R: Single;
begin
  if X < 0.0 then S := -1.0 else if X > 0.0 then S := 1.0 else S := 0.0;
  A := Abs(X);
  R := 1.0 + (0.278393 + (0.230389 + 0.078108 * (A * A)) * A) * A;
  R := R * R;
  Result := S - S / (R * R);
end;

function Gaussian1D(X, Sigma: Single): Single; inline;
begin
  Result := Exp(-(X * X) / (2.0 * Sigma * Sigma)) / (Sqrt(2.0 * Pi) * Sigma);
end;

function ShadowX(X, Y, Sigma, Rad, HalfW, HalfH: Single): Single; inline;
var
  Delta, Curved, K, IntLo, IntHi: Single;
begin
  Delta := Min(HalfH - Rad - Abs(Y), 0.0);
  Curved := HalfW - Rad + Sqrt(Max(0.0, Rad * Rad - Delta * Delta));
  K := Sqrt(0.5) / Sigma;
  IntLo := 0.5 + 0.5 * ErfApprox((X - Curved) * K);
  IntHi := 0.5 + 0.5 * ErfApprox((X + Curved) * K);
  Result := IntHi - IntLo;
end;

procedure RasterizeShadow(var FB: TLuniFramebuffer; const Inst: TLuniInstance);
var
  X0, Y0, X1, Y1, X, Y, I: Integer;
  RX, RY, RW, RH, CX, CY, HalfW, HalfH, Rad, Sigma, Grow: Single;
  PX, PY, Lo, Hi, StartY, EndY, StepY, SY, Cov: Single;
begin
  RX := Inst.Rect[0]; RY := Inst.Rect[1]; RW := Inst.Rect[2]; RH := Inst.Rect[3];
  if (RW <= 0.0) or (RH <= 0.0) or (Inst.Fill[3] <= 0.0001) then Exit;

  Sigma := Max(Inst.Params[2], 0.5);
  Grow := Sigma * 3.0 + 1.0;
  X0 := Max(0, Floor(Max(RX - Grow, Inst.Clip[0])));
  Y0 := Max(0, Floor(Max(RY - Grow, Inst.Clip[1])));
  X1 := Min(FB.Width - 1, Ceil(Min(RX + RW + Grow, Inst.Clip[2])));
  Y1 := Min(FB.Height - 1, Ceil(Min(RY + RH + Grow, Inst.Clip[3])));

  HalfW := RW * 0.5;
  HalfH := RH * 0.5;
  CX := RX + HalfW;
  CY := RY + HalfH;
  Rad := Min(Inst.Radii[0], Min(HalfW, HalfH));

  for Y := Y0 to Y1 do
  begin
    PY := (Y + 0.5) - CY;
    Lo := PY - HalfH;
    Hi := PY + HalfH;
    StartY := Max(-3.0 * Sigma, Lo);
    EndY := Min(3.0 * Sigma, Hi);
    if EndY <= StartY then Continue;
    StepY := (EndY - StartY) / 4.0;

    for X := X0 to X1 do
    begin
      PX := (X + 0.5) - CX;
      if (Abs(PX) <= HalfW - 6.0 * Sigma) and (Abs(PY) <= HalfH - Rad - 6.0 * Sigma) then
        Cov := 0.99863125
      else
      begin
        Cov := 0.0;
        SY := StartY + StepY * 0.5;
        for I := 0 to 3 do
        begin
          Cov := Cov + ShadowX(PX, PY - SY, Sigma, Rad, HalfW, HalfH) * Gaussian1D(SY, Sigma) * StepY;
          SY := SY + StepY;
        end;
      end;
      if Cov > 0.001 then
        BlendPixel(FB, X, Y, Inst.Fill[0] * Cov, Inst.Fill[1] * Cov, Inst.Fill[2] * Cov, Inst.Fill[3] * Cov);
    end;
  end;
end;

procedure RasterizeGlyph(var FB: TLuniFramebuffer; const Inst: TLuniInstance; TextSys: TLuniTextSystem);
var
  X0, Y0, X1, Y1, X, Y, GX, GY, AX, AY: Integer;
  RX, RY, RW, RH, U, V, Cov: Single;
  CodePt: LongWord;
  Bits: Byte;
begin
  RX := Inst.Rect[0]; RY := Inst.Rect[1]; RW := Inst.Rect[2]; RH := Inst.Rect[3];
  if (RW <= 0.0) or (RH <= 0.0) then Exit;

  X0 := Max(0, Floor(Max(RX, Inst.Clip[0])));
  Y0 := Max(0, Floor(Max(RY, Inst.Clip[1])));
  X1 := Min(FB.Width - 1, Ceil(Min(RX + RW, Inst.Clip[2])) - 1);
  Y1 := Min(FB.Height - 1, Ceil(Min(RY + RH, Inst.Clip[3])) - 1);

  if (Inst.Params[2] >= 0.5) and (TextSys <> nil) then
  begin
    { Sample FreeType R8 glyph bitmap from TextSys atlas }
    for Y := Y0 to Y1 do
    begin
      GY := Floor((Y + 0.5) - RY);
      if (GY < 0) or (GY >= Round(Inst.Uv[3])) then Continue;
      AY := Round(Inst.Uv[1]) + GY;
      for X := X0 to X1 do
      begin
        GX := Floor((X + 0.5) - RX);
        if (GX < 0) or (GX >= Round(Inst.Uv[2])) then Continue;
        AX := Round(Inst.Uv[0]) + GX;
        Cov := TextSys.SampleAtlasR8(AX, AY) / 255.0;
        if Cov > 0.002 then
          BlendPixel(FB, X, Y, Inst.Fill[0] * Cov, Inst.Fill[1] * Cov, Inst.Fill[2] * Cov, Inst.Fill[3] * Cov);
      end;
    end;
    Exit;
  end;

  CodePt := Round(Inst.Uv[0]);
  for Y := Y0 to Y1 do
  begin
    V := ((Y + 0.5) - RY) / RH;
    GY := Floor(V * 8.0);
    if (GY < 0) or (GY > 7) then Continue;
    Bits := GlyphRowBits(CodePt, GY);
    if Bits = 0 then Continue;
    for X := X0 to X1 do
    begin
      U := ((X + 0.5) - RX) / RW;
      GX := Floor(U * 8.0);
      if (GX >= 0) and (GX <= 7) and ((Bits and (1 shl (7 - GX))) <> 0) then
        BlendPixel(FB, X, Y, Inst.Fill[0], Inst.Fill[1], Inst.Fill[2], Inst.Fill[3]);
    end;
  end;
end;

procedure RasterizeImage(var FB: TLuniFramebuffer; const Inst: TLuniInstance; ImgAtlas: TLuniImageAtlas);
var
  SlotIdx, X0, Y0, X1, Y1, X, Y: Integer;
  Slot: TImageAtlasSlot;
  RX, RY, RW, RH, CX, CY, HalfW, HalfH, R, D, Cov, U, V, Opacity, SA: Single;
  Filter: TImageFilter;
  RB, GB, BB, AB: Byte;
begin
  if ImgAtlas = nil then Exit;
  SlotIdx := Round(Inst.Border[0]);
  Slot := ImgAtlas.GetSlot(SlotIdx);
  if not Slot.Valid then Exit;

  RX := Inst.Rect[0]; RY := Inst.Rect[1]; RW := Inst.Rect[2]; RH := Inst.Rect[3];
  if (RW <= 0.0) or (RH <= 0.0) then Exit;

  X0 := Max(0, Floor(Max(RX - 1.0, Inst.Clip[0])));
  Y0 := Max(0, Floor(Max(RY - 1.0, Inst.Clip[1])));
  X1 := Min(FB.Width - 1, Ceil(Min(RX + RW + 1.0, Inst.Clip[2])));
  Y1 := Min(FB.Height - 1, Ceil(Min(RY + RH + 1.0, Inst.Clip[3])));

  HalfW := RW * 0.5; HalfH := RH * 0.5;
  CX := RX + HalfW; CY := RY + HalfH;
  R := Min(Inst.Radii[0], Min(HalfW, HalfH));
  if Round(Inst.Params[0]) = Ord(ifNearest) then Filter := ifNearest else Filter := ifLinear;
  Opacity := Inst.Fill[3];

  for Y := Y0 to Y1 do
    for X := X0 to X1 do
    begin
      D := RoundedRectSDF((X + 0.5) - CX, (Y + 0.5) - CY, HalfW, HalfH, R);
      Cov := 1.0 - SmoothStep(-0.5, 0.5, D);
      if Cov <= 0.001 then Continue;

      U := ((X + 0.5) - RX) / RW;
      V := ((Y + 0.5) - RY) / RH;
      ImgAtlas.SampleRGBA(U, V, Filter, Slot, RB, GB, BB, AB);
      SA := (AB / 255.0) * Opacity * Cov;
      if SA > 0.001 then
        BlendPixel(FB, X, Y,
          SrgbDecode(RB / 255.0) * SA,
          SrgbDecode(GB / 255.0) * SA,
          SrgbDecode(BB / 255.0) * SA,
          SA);
    end;
end;

procedure RasterizeInstancesWithAtlases(var FB: TLuniFramebuffer; const Instances: TLuniInstanceArray;
  TextSys: TLuniTextSystem; ImgAtlas: TLuniImageAtlas);
var
  I, KindInt: Integer;
begin
  for I := 0 to High(Instances) do
  begin
    KindInt := Round(Instances[I].Params[1]);
    case KindInt of
      Ord(lkRect): RasterizeRectOrGradient(FB, Instances[I], False);
      Ord(lkShadow): RasterizeShadow(FB, Instances[I]);
      Ord(lkGlyph): RasterizeGlyph(FB, Instances[I], TextSys);
      Ord(lkGradient): RasterizeRectOrGradient(FB, Instances[I], True);
      Ord(lkImage): RasterizeImage(FB, Instances[I], ImgAtlas);
    end;
  end;
end;

procedure RasterizeInstances(var FB: TLuniFramebuffer; const Instances: TLuniInstanceArray);
begin
  RasterizeInstancesWithAtlases(FB, Instances, nil, nil);
end;

procedure SaveFramebufferPPM(const FB: TLuniFramebuffer; const FilePath: string);
var
  FS: TFileStream;
  Header: string;
  RowBuf: array of Byte;
  Y, X, SrcIdx, DstIdx: Integer;
begin
  FS := TFileStream.Create(FilePath, fmCreate);
  try
    Header := Format('P6'#10'%d %d'#10'255'#10, [FB.Width, FB.Height]);
    FS.WriteBuffer(Header[1], Length(Header));
    SetLength(RowBuf, FB.Width * 3);
    for Y := 0 to FB.Height - 1 do
    begin
      for X := 0 to FB.Width - 1 do
      begin
        SrcIdx := (Y * FB.Width + X) * 4;
        DstIdx := X * 3;
        RowBuf[DstIdx] := FB.Pixels[SrcIdx];
        RowBuf[DstIdx + 1] := FB.Pixels[SrcIdx + 1];
        RowBuf[DstIdx + 2] := FB.Pixels[SrcIdx + 2];
      end;
      if FB.Width > 0 then
        FS.WriteBuffer(RowBuf[0], FB.Width * 3);
    end;
  finally
    FS.Free;
  end;
end;

function SaveFramebufferAuto(const FB: TLuniFramebuffer; const FilePath: string): Boolean;
begin
  if LowerCase(ExtractFileExt(FilePath)) = '.png' then
    Result := SaveRGBAAsPNG(FB.Width, FB.Height, FB.Pixels, FilePath)
  else
  begin
    SaveFramebufferPPM(FB, FilePath);
    Result := True;
  end;
end;

end.
