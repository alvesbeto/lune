unit luni_ref;

{$mode objfpc}{$H+}

{ Scalar CPU reference renderer (luni_ref) ported from crates/rune-ref + shaders/shader.wgsl.
  Rasterizes 128-byte TLuniInstance streams into RGBA8 buffers and PNG/PPM files with
  antialiased rounded-rect SDFs, borders, FreeType R8 atlas glyphs, and RGBA images. }

interface

uses
  SysUtils, Classes, Math,
  luni_core_color, luni_core_blend_mode, luni_image_place, luni_image, luni_text, luni_render_types;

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

procedure BlendPixelPremulMode(var FB: TLuniFramebuffer; X, Y: Integer;
  const Src, Dst: TPremulRgba; Mode: TBlendMode); inline;
var
  Idx: Integer;
  OutC: TPremulRgba;
  InvOutA: Single;
begin
  if Src[3] <= 0.0001 then Exit;
  OutC := BlendPremulUnorm(Mode, Src, Dst);
  if OutC[3] <= 0.0001 then Exit;
  Idx := (Y * FB.Width + X) * 4;
  InvOutA := 1.0 / OutC[3];
  FB.Pixels[Idx]     := ToByte(SrgbEncode(OutC[0] * InvOutA));
  FB.Pixels[Idx + 1] := ToByte(SrgbEncode(OutC[1] * InvOutA));
  FB.Pixels[Idx + 2] := ToByte(SrgbEncode(OutC[2] * InvOutA));
  FB.Pixels[Idx + 3] := ToByte(OutC[3]);
end;

procedure ReadFbPremulLinear(const FB: TLuniFramebuffer; X, Y: Integer; out Dst: TPremulRgba); inline;
var
  Idx: Integer;
  DA: Single;
begin
  if (X < 0) or (Y < 0) or (X >= FB.Width) or (Y >= FB.Height) then
  begin
    Dst := Default(TPremulRgba);
    Exit;
  end;
  Idx := (Y * FB.Width + X) * 4;
  DA := FB.Pixels[Idx + 3] / 255.0;
  Dst[0] := SrgbDecode(FB.Pixels[Idx] / 255.0) * DA;
  Dst[1] := SrgbDecode(FB.Pixels[Idx + 1] / 255.0) * DA;
  Dst[2] := SrgbDecode(FB.Pixels[Idx + 2] / 255.0) * DA;
  Dst[3] := DA;
end;

procedure BlendPixel(var FB: TLuniFramebuffer; X, Y: Integer; SR, SG, SB, SA: Single); inline;
var
  Src, Dst: TPremulRgba;
begin
  if SA <= 0.0001 then Exit;
  Src[0] := SR; Src[1] := SG; Src[2] := SB; Src[3] := SA;
  ReadFbPremulLinear(FB, X, Y, Dst);
  BlendPixelPremulMode(FB, X, Y, Src, Dst, bmNormal);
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

procedure RasterizeInsetShadow(var FB: TLuniFramebuffer; const Inst: TLuniInstance);
var
  X0, Y0, X1, Y1, X, Y, I: Integer;
  RX, RY, RW, RH, CX, CY, HalfW, HalfH, Rad, Spread, Sigma: Single;
  IHW, IHH, IRad, PX, PY, QX, QY, OuterCov, Lit, Cov: Single;
  StartY, EndY, StepY, SY: Single;
begin
  RX := Inst.Rect[0]; RY := Inst.Rect[1]; RW := Inst.Rect[2]; RH := Inst.Rect[3];
  if (RW <= 0.0) or (RH <= 0.0) or (Inst.Fill[3] <= 0.0001) then Exit;

  X0 := Max(0, Floor(Max(RX - 1.0, Inst.Clip[0])));
  Y0 := Max(0, Floor(Max(RY - 1.0, Inst.Clip[1])));
  X1 := Min(FB.Width - 1, Ceil(Min(RX + RW + 1.0, Inst.Clip[2])));
  Y1 := Min(FB.Height - 1, Ceil(Min(RY + RH + 1.0, Inst.Clip[3])));

  HalfW := RW * 0.5; HalfH := RH * 0.5;
  CX := RX + HalfW; CY := RY + HalfH;
  Rad := Min(Inst.Radii[0], Min(HalfW, HalfH));
  Spread := Inst.Params[0];
  Sigma := Inst.Params[2];
  IHW := Max(0.0, HalfW - Spread);
  IHH := Max(0.0, HalfH - Spread);
  IRad := Max(0.0, Min(Rad - Spread, Min(IHW, IHH)));

  for Y := Y0 to Y1 do
    for X := X0 to X1 do
    begin
      PX := (X + 0.5) - CX;
      PY := (Y + 0.5) - CY;
      OuterCov := 1.0 - SmoothStep(-0.5, 0.5, RoundedRectSDF(PX, PY, HalfW, HalfH, Rad));
      if OuterCov <= 0.001 then Continue;
      QX := PX - Inst.Uv[0];
      QY := PY - Inst.Uv[1];
      if Sigma < 0.3 then
        Lit := 1.0 - SmoothStep(-0.5, 0.5, RoundedRectSDF(QX, QY, IHW, IHH, IRad))
      else
      begin
        StartY := Max(-3.0 * Sigma, QY - IHH);
        EndY := Min(3.0 * Sigma, QY + IHH);
        Lit := 0.0;
        if EndY > StartY then
        begin
          StepY := (EndY - StartY) / 4.0;
          SY := StartY + StepY * 0.5;
          for I := 0 to 3 do
          begin
            Lit := Lit + ShadowX(QX, QY - SY, Sigma, IRad, IHW, IHH) * Gaussian1D(SY, Sigma) * StepY;
            SY := SY + StepY;
          end;
        end;
      end;
      Cov := OuterCov * (1.0 - Clamp01(Lit));
      if Cov > 0.001 then
        BlendPixel(FB, X, Y, Inst.Fill[0] * Cov, Inst.Fill[1] * Cov, Inst.Fill[2] * Cov, Inst.Fill[3] * Cov);
    end;
end;

procedure RasterizeSegment(var FB: TLuniFramebuffer; const Inst: TLuniInstance);
var
  X0, Y0, X1, Y1, X, Y: Integer;
  AX, AY, BX, BY, HW, W, Weight, ABX, ABY, Len, DirX, DirY: Single;
  APX, APY, Along, ClampedAlong, PX, PY, D, Across, QX, QY, Cov: Single;
  RoundCap: Boolean;
begin
  if Inst.Fill[3] <= 0.0001 then Exit;
  AX := Inst.Radii[0]; AY := Inst.Radii[1];
  BX := Inst.Radii[2]; BY := Inst.Radii[3];
  HW := Inst.Params[0];
  RoundCap := Inst.Params[2] > 0.5;
  W := Max(HW, 0.5);
  Weight := Min(HW * 2.0, 1.0);

  X0 := Max(0, Floor(Max(Inst.Rect[0], Inst.Clip[0])));
  Y0 := Max(0, Floor(Max(Inst.Rect[1], Inst.Clip[1])));
  X1 := Min(FB.Width - 1, Ceil(Min(Inst.Rect[0] + Inst.Rect[2], Inst.Clip[2])));
  Y1 := Min(FB.Height - 1, Ceil(Min(Inst.Rect[1] + Inst.Rect[3], Inst.Clip[3])));

  ABX := BX - AX; ABY := BY - AY;
  Len := Sqrt(ABX * ABX + ABY * ABY);
  if Len >= 1e-4 then
  begin
    DirX := ABX / Len;
    DirY := ABY / Len;
  end
  else
  begin
    DirX := 1.0; DirY := 0.0;
  end;

  for Y := Y0 to Y1 do
    for X := X0 to X1 do
    begin
      PX := X + 0.5; PY := Y + 0.5;
      APX := PX - AX; APY := PY - AY;
      if Len < 1e-4 then
      begin
        if not RoundCap then Continue;
        D := Sqrt(APX * APX + APY * APY) - W;
      end
      else
      begin
        Along := APX * DirX + APY * DirY;
        if RoundCap then
        begin
          ClampedAlong := Clamp01(Along / Len) * Len;
          D := Sqrt(Sqr(APX - DirX * ClampedAlong) + Sqr(APY - DirY * ClampedAlong)) - W;
        end
        else
        begin
          Across := Abs(DirX * APY - DirY * APX);
          QX := Abs(Along - Len * 0.5) - Len * 0.5;
          QY := Across - W;
          D := Min(Max(QX, QY), 0.0) + Sqrt(Sqr(Max(QX, 0.0)) + Sqr(Max(QY, 0.0)));
        end;
      end;
      Cov := Clamp01(0.5 - D) * Weight;
      if Cov > 0.001 then
        BlendPixel(FB, X, Y, Inst.Fill[0] * Cov, Inst.Fill[1] * Cov, Inst.Fill[2] * Cov, Inst.Fill[3] * Cov);
    end;
end;

function EdgeSD(PX, PY, AX, AY, BX, BY, CX, CY: Single): Single; inline;
var
  EX, EY, L, NX, NY, S: Single;
begin
  EX := BX - AX; EY := BY - AY;
  L := Max(Sqrt(EX * EX + EY * EY), 1e-6);
  NX := -EY / L; NY := EX / L;
  if (CX - AX) * NX + (CY - AY) * NY >= 0.0 then S := 1.0 else S := -1.0;
  Result := ((PX - AX) * NX + (PY - AY) * NY) * S;
end;

function EdgeOwns(PX, PY, AX, AY, BX, BY, CX, CY: Single): Boolean; inline;
var
  Swap: Boolean;
  LoX, LoY, HiX, HiY, EX, EY, Side, V: Single;
begin
  Swap := (AX > BX) or ((AX = BX) and (AY > BY));
  if Swap then begin LoX := BX; LoY := BY; HiX := AX; HiY := AY; end
  else begin LoX := AX; LoY := AY; HiX := BX; HiY := BY; end;
  EX := HiX - LoX; EY := HiY - LoY;
  Side := EX * (CY - LoY) - EY * (CX - LoX);
  V := EX * (PY - LoY) - EY * (PX - LoX);
  if Side > 0.0 then Result := V >= 0.0 else Result := V < 0.0;
end;

function EdgeSoft(PX, PY, AX, AY, BX, BY, CX, CY: Single): Single; inline;
var
  D, EX, EY, Denom, T: Single;
begin
  D := EdgeSD(PX, PY, AX, AY, BX, BY, CX, CY);
  EX := BX - AX; EY := BY - AY;
  Denom := Max(EX * EX + EY * EY, 1e-6);
  T := ((PX - AX) * EX + (PY - AY) * EY) / Denom;
  if (T < 0.0) or (T > 1.0) then
  begin
    if D >= 0.0 then Result := 1.0 else Result := 0.0;
  end
  else
    Result := Clamp01(D + 0.5);
end;

procedure RasterizeTriangle(var FB: TLuniFramebuffer; const Inst: TLuniInstance);
var
  X0, Y0, X1, Y1, X, Y: Integer;
  AX, AY, BX, BY, CX, CY, PX, PY, Cov: Single;
  AA: LongWord;
begin
  if Inst.Fill[3] <= 0.0001 then Exit;
  AX := Inst.Radii[0]; AY := Inst.Radii[1];
  BX := Inst.Radii[2]; BY := Inst.Radii[3];
  CX := Inst.Uv[0];    CY := Inst.Uv[1];
  AA := Round(Inst.Params[0]);

  X0 := Max(0, Floor(Max(Inst.Rect[0], Inst.Clip[0])));
  Y0 := Max(0, Floor(Max(Inst.Rect[1], Inst.Clip[1])));
  X1 := Min(FB.Width - 1, Ceil(Min(Inst.Rect[0] + Inst.Rect[2], Inst.Clip[2])));
  Y1 := Min(FB.Height - 1, Ceil(Min(Inst.Rect[1] + Inst.Rect[3], Inst.Clip[3])));

  for Y := Y0 to Y1 do
    for X := X0 to X1 do
    begin
      PX := X + 0.5; PY := Y + 0.5;
      Cov := 1.0;
      if (AA and 1) <> 0 then Cov := Cov * EdgeSoft(PX, PY, AX, AY, BX, BY, CX, CY)
      else if not EdgeOwns(PX, PY, AX, AY, BX, BY, CX, CY) then Continue;
      if (AA and 2) <> 0 then Cov := Cov * EdgeSoft(PX, PY, BX, BY, CX, CY, AX, AY)
      else if not EdgeOwns(PX, PY, BX, BY, CX, CY, AX, AY) then Continue;
      if (AA and 4) <> 0 then Cov := Cov * EdgeSoft(PX, PY, CX, CY, AX, AY, BX, BY)
      else if not EdgeOwns(PX, PY, CX, CY, AX, AY, BX, BY) then Continue;
      if Cov > 0.001 then
        BlendPixel(FB, X, Y, Inst.Fill[0] * Cov, Inst.Fill[1] * Cov, Inst.Fill[2] * Cov, Inst.Fill[3] * Cov);
    end;
end;

procedure RasterizeDashedBorder(var FB: TLuniFramebuffer; const Inst: TLuniInstance);
var
  X0, Y0, X1, Y1, X, Y: Integer;
  RX, RY, RW, RH, CX, CY, HalfW, HalfH, Rad, BW, D, Ring, PX, PY: Single;
  DashLen, GapLen, Phase, Nominal, Perim, K, Period, Dash, A, M, DCov, TFrac: Single;
  SR, SG, SB, SA: Single;
begin
  RX := Inst.Rect[0]; RY := Inst.Rect[1]; RW := Inst.Rect[2]; RH := Inst.Rect[3];
  if (RW <= 0.0) or (RH <= 0.0) then Exit;
  BW := Max(0.5, Inst.Params[0]);
  HalfW := RW * 0.5; HalfH := RH * 0.5;
  CX := RX + HalfW; CY := RY + HalfH;
  Rad := Min(Inst.Radii[0], Min(HalfW, HalfH));
  DashLen := Max(1.0, Inst.Uv[0]); GapLen := Max(1.0, Inst.Uv[1]); Phase := Inst.Uv[2];
  Perim := Max(4.0, 2.0 * (Max(0.0, RW - 2.0 * Rad) + Max(0.0, RH - 2.0 * Rad)) + 2.0 * Pi * Rad);
  Nominal := DashLen + GapLen;
  K := Max(Perim, 0.001) / (Max(Round(Perim / Nominal), 1) * Nominal);
  Period := Nominal * K;
  Dash := DashLen * K;

  X0 := Max(0, Floor(Max(RX - 1.0, Inst.Clip[0])));
  Y0 := Max(0, Floor(Max(RY - 1.0, Inst.Clip[1])));
  X1 := Min(FB.Width - 1, Ceil(Min(RX + RW + 1.0, Inst.Clip[2])));
  Y1 := Min(FB.Height - 1, Ceil(Min(RY + RH + 1.0, Inst.Clip[3])));

  for Y := Y0 to Y1 do
  begin
    TFrac := Clamp01(((Y + 0.5) - RY) / Max(RH, 1.0));
    SR := Inst.Fill[0] + (Inst.Border[0] - Inst.Fill[0]) * TFrac;
    SG := Inst.Fill[1] + (Inst.Border[1] - Inst.Fill[1]) * TFrac;
    SB := Inst.Fill[2] + (Inst.Border[2] - Inst.Fill[2]) * TFrac;
    SA := Inst.Fill[3] + (Inst.Border[3] - Inst.Fill[3]) * TFrac;
    for X := X0 to X1 do
    begin
      PX := (X + 0.5) - CX;
      PY := (Y + 0.5) - CY;
      D := RoundedRectSDF(PX, PY, HalfW, HalfH, Rad);
      Ring := Clamp01(0.5 - D) - Clamp01(0.5 - (D + BW));
      if Ring <= 0.001 then Continue;
      A := ((ArcTan2(PY, PX) + Pi) / (2.0 * Pi)) * Perim + Phase * K - Dash * 0.5;
      M := A - Period * Floor(A / Period + 0.5);
      DCov := Clamp01(Dash * 0.5 - Abs(M) + 0.5);
      if DCov * Ring > 0.001 then
        BlendPixel(FB, X, Y, SR * Ring * DCov, SG * Ring * DCov, SB * Ring * DCov, SA * Ring * DCov);
    end;
  end;
end;

procedure RasterizeRadialGradient(var FB: TLuniFramebuffer; const Inst: TLuniInstance);
var
  X0, Y0, X1, Y1, X, Y: Integer;
  RX, RY, RW, RH, CX, CY, HalfW, HalfH, Rad, D, Cov, PX, PY, T, QX, QY, Ang, Turn: Single;
  SR, SG, SB, SA: Single;
begin
  RX := Inst.Rect[0]; RY := Inst.Rect[1]; RW := Inst.Rect[2]; RH := Inst.Rect[3];
  if (RW <= 0.0) or (RH <= 0.0) then Exit;
  HalfW := RW * 0.5; HalfH := RH * 0.5;
  CX := RX + HalfW; CY := RY + HalfH;
  Rad := Min(Inst.Radii[0], Min(HalfW, HalfH));

  X0 := Max(0, Floor(Max(RX - 1.0, Inst.Clip[0])));
  Y0 := Max(0, Floor(Max(RY - 1.0, Inst.Clip[1])));
  X1 := Min(FB.Width - 1, Ceil(Min(RX + RW + 1.0, Inst.Clip[2])));
  Y1 := Min(FB.Height - 1, Ceil(Min(RY + RH + 1.0, Inst.Clip[3])));

  for Y := Y0 to Y1 do
    for X := X0 to X1 do
    begin
      PX := X + 0.5; PY := Y + 0.5;
      D := RoundedRectSDF(PX - CX, PY - CY, HalfW, HalfH, Rad);
      Cov := Clamp01(0.5 - D);
      if Cov <= 0.001 then Continue;
      if Inst.Uv[2] > 0.0 then
        T := Clamp01(Sqrt(Sqr((PX - RX - Inst.Uv[0]) / Max(1.0, Inst.Uv[2])) +
                          Sqr((PY - RY - Inst.Uv[1]) / Max(1.0, Inst.Uv[3]))))
      else if Inst.Uv[2] < 0.0 then
      begin
        QX := PX - RX - Inst.Uv[0];
        QY := PY - RY - Inst.Uv[1];
        Ang := ArcTan2(QX, -QY) - Inst.Uv[3];
        Turn := Ang * 0.159154943;
        T := Turn - Floor(Turn);
      end
      else
        T := Clamp01(0.5 + (PX - CX) * Inst.Uv[0] + (PY - CY) * Inst.Uv[1]);

      SR := (Inst.Fill[0] + (Inst.Border[0] - Inst.Fill[0]) * T) * Cov;
      SG := (Inst.Fill[1] + (Inst.Border[1] - Inst.Fill[1]) * T) * Cov;
      SB := (Inst.Fill[2] + (Inst.Border[2] - Inst.Fill[2]) * T) * Cov;
      SA := (Inst.Fill[3] + (Inst.Border[3] - Inst.Fill[3]) * T) * Cov;
      BlendPixel(FB, X, Y, SR, SG, SB, SA);
    end;
end;

procedure RasterizeBackdropBlur(var FB: TLuniFramebuffer; const Inst: TLuniInstance);
var
  X0, Y0, X1, Y1, X, Y, DX, DY, RadBlur, SX, SY, Cnt, SrcP: Integer;
  RX, RY, RW, RH, CX, CY, HalfW, HalfH, Rad, D, Cov: Single;
  CopyPix: array of Byte;
  SumR, SumG, SumB, BR, BG, BB, TintA, OutR, OutG, OutB: Single;
begin
  RX := Inst.Rect[0]; RY := Inst.Rect[1]; RW := Inst.Rect[2]; RH := Inst.Rect[3];
  if (RW <= 0.0) or (RH <= 0.0) or (Length(FB.Pixels) = 0) then Exit;

  X0 := Max(0, Floor(Max(RX, Inst.Clip[0])));
  Y0 := Max(0, Floor(Max(RY, Inst.Clip[1])));
  X1 := Min(FB.Width - 1, Ceil(Min(RX + RW, Inst.Clip[2])));
  Y1 := Min(FB.Height - 1, Ceil(Min(RY + RH, Inst.Clip[3])));
  if (X1 < X0) or (Y1 < Y0) then Exit;

  CopyPix := Copy(FB.Pixels, 0, Length(FB.Pixels));
  HalfW := RW * 0.5; HalfH := RH * 0.5;
  CX := RX + HalfW; CY := RY + HalfH;
  Rad := Min(Inst.Radii[0], Min(HalfW, HalfH));
  RadBlur := EnsureRange(Round(Inst.Params[0] * 0.35), 1, 6);
  TintA := Clamp01(Inst.Fill[3]);

  for Y := Y0 to Y1 do
    for X := X0 to X1 do
    begin
      D := RoundedRectSDF((X + 0.5) - CX, (Y + 0.5) - CY, HalfW, HalfH, Rad);
      Cov := 1.0 - SmoothStep(-0.5, 0.5, D);
      if Cov <= 0.001 then Continue;

      SumR := 0.0; SumG := 0.0; SumB := 0.0; Cnt := 0;
      for DY := -RadBlur to RadBlur do
      begin
        SY := EnsureRange(Y + DY, 0, FB.Height - 1);
        for DX := -RadBlur to RadBlur do
        begin
          SX := EnsureRange(X + DX, 0, FB.Width - 1);
          SrcP := (SY * FB.Width + SX) * 4;
          SumR := SumR + SrgbDecode(CopyPix[SrcP] / 255.0);
          SumG := SumG + SrgbDecode(CopyPix[SrcP + 1] / 255.0);
          SumB := SumB + SrgbDecode(CopyPix[SrcP + 2] / 255.0);
          Inc(Cnt);
        end;
      end;

      BR := SumR / Cnt;
      BG := SumG / Cnt;
      BB := SumB / Cnt;
      OutR := BR * (1.0 - TintA) + Inst.Fill[0];
      OutG := BG * (1.0 - TintA) + Inst.Fill[1];
      OutB := BB * (1.0 - TintA) + Inst.Fill[2];
      BlendPixel(FB, X, Y, OutR * Cov, OutG * Cov, OutB * Cov, Cov);
    end;
end;

procedure RasterizeRange(var FB: TLuniFramebuffer; const Instances: TLuniInstanceArray;
  TextSys: TLuniTextSystem; ImgAtlas: TLuniImageAtlas; var Idx: Integer);
var
  KindInt, X, Y, X0, Y0, X1, Y1, Off: Integer;
  SX, SY, DX, DY, CosA, SinA, PX, PY, PivotX, PivotY, Opacity, AngleRad: Single;
  IX0, IY0, FX: Integer;
  C00, C10, C01, C11: array[0..3] of Single;
  LayerFB: TLuniFramebuffer;
  Inst: TLuniInstance;
  LayerMode: TBlendMode;
  SrcPx, DstPx: TPremulRgba;

  procedure ReadLinPremul(const Src: TLuniFramebuffer; QX, QY: Integer; out R, G, B, A: Single); inline;
  var
    P: Integer;
  begin
    if (QX < 0) or (QY < 0) or (QX >= Src.Width) or (QY >= Src.Height) then
    begin
      R := 0.0; G := 0.0; B := 0.0; A := 0.0;
      Exit;
    end;
    P := (QY * Src.Width + QX) * 4;
    A := Src.Pixels[P + 3] / 255.0;
    R := SrgbDecode(Src.Pixels[P] / 255.0) * A;
    G := SrgbDecode(Src.Pixels[P + 1] / 255.0) * A;
    B := SrgbDecode(Src.Pixels[P + 2] / 255.0) * A;
  end;

begin
  while Idx <= High(Instances) do
  begin
    Inst := Instances[Idx];
    KindInt := Round(Inst.Params[1]);
    if KindInt = Ord(lkLayerEnd) then
    begin
      Inc(Idx);
      Exit;
    end;
    if KindInt = Ord(lkLayer) then
    begin
      Opacity := InstanceLayerOpacity(Inst);
      LayerMode := InstanceLayerBlendMode(Inst);
      AngleRad := Inst.Border[1];
      PivotX := Inst.Border[2];
      PivotY := Inst.Border[3];
      LayerFB := CreateFramebuffer(FB.Width, FB.Height);
      Inc(Idx);
      RasterizeRange(LayerFB, Instances, TextSys, ImgAtlas, Idx);

      if Opacity > 0.001 then
      begin
        X0 := Max(0, Floor(Inst.Clip[0]));
        Y0 := Max(0, Floor(Inst.Clip[1]));
        X1 := Min(FB.Width - 1, Ceil(Inst.Clip[2]));
        Y1 := Min(FB.Height - 1, Ceil(Inst.Clip[3]));
        if Abs(AngleRad) <= 1e-5 then
        begin
          for Y := Y0 to Y1 do
            for X := X0 to X1 do
            begin
              Off := (Y * LayerFB.Width + X) * 4;
              if LayerFB.Pixels[Off + 3] = 0 then Continue;
              ReadLinPremul(LayerFB, X, Y, C00[0], C00[1], C00[2], C00[3]);
              SrcPx[0] := C00[0] * Opacity; SrcPx[1] := C00[1] * Opacity;
              SrcPx[2] := C00[2] * Opacity; SrcPx[3] := C00[3] * Opacity;
              ReadFbPremulLinear(FB, X, Y, DstPx);
              BlendPixelPremulMode(FB, X, Y, SrcPx, DstPx, LayerMode);
            end;
        end
        else
        begin
          CosA := Cos(-AngleRad);
          SinA := Sin(-AngleRad);
          for Y := Y0 to Y1 do
            for X := X0 to X1 do
            begin
              PX := (X + 0.5) - PivotX;
              PY := (Y + 0.5) - PivotY;
              SX := PivotX + PX * CosA - PY * SinA - 0.5;
              SY := PivotY + PX * SinA + PY * CosA - 0.5;
              IX0 := Floor(SX); IY0 := Floor(SY);
              if (IX0 < -1) or (IY0 < -1) or (IX0 >= LayerFB.Width) or (IY0 >= LayerFB.Height) then Continue;
              DX := SX - IX0; DY := SY - IY0;
              ReadLinPremul(LayerFB, IX0, IY0, C00[0], C00[1], C00[2], C00[3]);
              ReadLinPremul(LayerFB, IX0 + 1, IY0, C10[0], C10[1], C10[2], C10[3]);
              ReadLinPremul(LayerFB, IX0, IY0 + 1, C01[0], C01[1], C01[2], C01[3]);
              ReadLinPremul(LayerFB, IX0 + 1, IY0 + 1, C11[0], C11[1], C11[2], C11[3]);
              for FX := 0 to 3 do
                C00[FX] := ((C00[FX] * (1.0 - DX) + C10[FX] * DX) * (1.0 - DY) +
                            (C01[FX] * (1.0 - DX) + C11[FX] * DX) * DY) * Opacity;
              if C00[3] > 0.001 then
              begin
                SrcPx[0] := C00[0]; SrcPx[1] := C00[1]; SrcPx[2] := C00[2]; SrcPx[3] := C00[3];
                ReadFbPremulLinear(FB, X, Y, DstPx);
                BlendPixelPremulMode(FB, X, Y, SrcPx, DstPx, LayerMode);
              end;
            end;
        end;
      end;
      Continue;
    end;

    case KindInt of
      Ord(lkRect): RasterizeRectOrGradient(FB, Inst, False);
      Ord(lkShadow): RasterizeShadow(FB, Inst);
      Ord(lkGlyph): RasterizeGlyph(FB, Inst, TextSys);
      Ord(lkInset): RasterizeInsetShadow(FB, Inst);
      Ord(lkGradient): RasterizeRectOrGradient(FB, Inst, True);
      Ord(lkSegment): RasterizeSegment(FB, Inst);
      Ord(lkTriangle): RasterizeTriangle(FB, Inst);
      Ord(lkImage): RasterizeImage(FB, Inst, ImgAtlas);
      Ord(lkDashed): RasterizeDashedBorder(FB, Inst);
      Ord(lkRadial): RasterizeRadialGradient(FB, Inst);
      Ord(lkBackdropBlur): RasterizeBackdropBlur(FB, Inst);
    end;
    Inc(Idx);
  end;
end;

procedure RasterizeInstancesWithAtlases(var FB: TLuniFramebuffer; const Instances: TLuniInstanceArray;
  TextSys: TLuniTextSystem; ImgAtlas: TLuniImageAtlas);
var
  Idx: Integer;
begin
  Idx := 0;
  RasterizeRange(FB, Instances, TextSys, ImgAtlas, Idx);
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
