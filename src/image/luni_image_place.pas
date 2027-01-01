unit luni_image_place;

{$mode objfpc}{$H+}

{ Port of crates/rune-image/src/place.rs and mips.rs (scaled_dimensions + linear downsample) for Luni. }

interface

uses
  SysUtils, Math;

type
  TImageAlign = (iaStart, iaCenter, iaEnd);
  TSurfaceFit = (sfFit, sfFill, sfScaleDown);
  TImageFilter = (ifLinear, ifNearest);
  TPixelsWrap = (pwRepeat, pwMirror, pwExtend);

  TSurfacePlace = record
    AnchorX: TImageAlign;
    AnchorY: TImageAlign;
    Unscaled: Boolean;
  end;

  TRectF4 = array[0..3] of Single;

function SurfacePlaceCentred: TSurfacePlace;
function ImageRect(const Node: TRectF4; SrcW, SrcH: LongWord; Fit: TSurfaceFit;
  const Place: TSurfacePlace): TRectF4;
procedure ScaledDimensions(W, H, MaxPx: LongWord; out OutW, OutH: LongWord);
function DownsampleRgbaLinear(W, H: LongWord; const Src: array of Byte;
  NW, NH: LongWord; out OutBytes: TBytes): Boolean;

implementation

function SurfacePlaceCentred: TSurfacePlace;
begin
  Result.AnchorX := iaCenter;
  Result.AnchorY := iaCenter;
  Result.Unscaled := False;
end;

function AlignShare(A: TImageAlign): Single; inline;
begin
  case A of
    iaStart: Result := 0.0;
    iaCenter: Result := 0.5;
    iaEnd: Result := 1.0;
  end;
end;

function ImageRect(const Node: TRectF4; SrcW, SrcH: LongWord; Fit: TSurfaceFit;
  const Place: TSurfacePlace): TRectF4;
var
  SW, SH, A, B, Scale, Kx, Ky, W, H, X, Y: Single;
begin
  SW := SrcW;
  SH := SrcH;
  if (SW <= 0.0) or (SH <= 0.0) then
  begin
    Result[0] := Node[0];
    Result[1] := Node[1];
    Result[2] := 0.0;
    Result[3] := 0.0;
    Exit;
  end;

  if Place.Unscaled then
    Scale := 1.0
  else
  begin
    A := Node[2] / SW;
    B := Node[3] / SH;
    case Fit of
      sfFit: Scale := Min(A, B);
      sfScaleDown: Scale := Min(Min(A, B), 1.0);
    else
      Scale := Max(A, B);
    end;
  end;

  Kx := AlignShare(Place.AnchorX);
  Ky := AlignShare(Place.AnchorY);
  W := SW * Scale;
  H := SH * Scale;
  X := Node[0] + (Node[2] - W) * Kx;
  Y := Node[1] + (Node[3] - H) * Ky;

  if Abs(Scale - 1.0) < 1e-6 then
  begin
    Result[0] := Round(X);
    Result[1] := Round(Y);
    Result[2] := W;
    Result[3] := H;
  end
  else
  begin
    Result[0] := X;
    Result[1] := Y;
    Result[2] := W;
    Result[3] := H;
  end;
end;

procedure ScaledDimensions(W, H, MaxPx: LongWord; out OutW, OutH: LongWord);
var
  Longest: LongWord;
  NH, NW: Double;
begin
  if W > H then Longest := W else Longest := H;
  if (MaxPx = 0) or (Longest <= MaxPx) then
  begin
    OutW := W;
    OutH := H;
    Exit;
  end;
  if W >= H then
  begin
    NH := Round((Double(H) * Double(MaxPx)) / Double(W));
    if NH < 1.0 then NH := 1.0
    else if NH > Double(MaxPx) then NH := Double(MaxPx);
    OutW := MaxPx;
    OutH := Round(NH);
  end
  else
  begin
    NW := Round((Double(W) * Double(MaxPx)) / Double(H));
    if NW < 1.0 then NW := 1.0
    else if NW > Double(MaxPx) then NW := Double(MaxPx);
    OutW := Round(NW);
    OutH := MaxPx;
  end;
end;

function SrgbToLinByte(V: Byte): Single; inline;
var
  C: Single;
begin
  C := V / 255.0;
  if C <= 0.04045 then
    Result := C / 12.92
  else
    Result := Power((C + 0.055) / 1.055, 2.4);
end;

function LinToSrgbByte(C: Single): Byte; inline;
var
  S: Single;
  N: Integer;
begin
  if C <= 0.0 then Exit(0);
  if C >= 1.0 then Exit(255);
  if C <= 0.0031308 then
    S := C * 12.92
  else
    S := 1.055 * Power(C, 1.0 / 2.4) - 0.055;
  N := Round(S * 255.0);
  if N < 0 then N := 0 else if N > 255 then N := 255;
  Result := Byte(N);
end;

function DownsampleRgbaLinear(W, H: LongWord; const Src: array of Byte;
  NW, NH: LongWord; out OutBytes: TBytes): Boolean;
var
  Y, X, SY, SX, SY0, SY1, SX0, SX1, SrcIdx, DstIdx: LongWord;
  WF, HF, NWF, NHF, X0, X1, Y0, Y1, WX, WY, Wgt, WSum, RSum, GSum, BSum, ASum, SA: Single;
begin
  if (W = 0) or (H = 0) or (NW = 0) or (NH = 0) or (Length(Src) <> Integer(W * H * 4)) then
  begin
    SetLength(OutBytes, 0);
    Exit(False);
  end;
  SetLength(OutBytes, NW * NH * 4);
  if (NW = W) and (NH = H) then
  begin
    Move(Src[0], OutBytes[0], Length(Src));
    Exit(True);
  end;

  WF := W; HF := H; NWF := NW; NHF := NH;
  for Y := 0 to NH - 1 do
  begin
    Y0 := Min(HF, (Y * HF) / NHF);
    Y1 := Min(HF, ((Y + 1) * HF) / NHF);
    SY0 := Floor(Y0);
    SY1 := Min(H, Ceil(Y1));
    for X := 0 to NW - 1 do
    begin
      X0 := Min(WF, (X * WF) / NWF);
      X1 := Min(WF, ((X + 1) * WF) / NWF);
      SX0 := Floor(X0);
      SX1 := Min(W, Ceil(X1));

      WSum := 0.0; RSum := 0.0; GSum := 0.0; BSum := 0.0; ASum := 0.0;
      if (SY1 > SY0) and (SX1 > SX0) then
        for SY := SY0 to SY1 - 1 do
        begin
          WY := Min(Y1, SY + 1.0) - Max(Y0, SY * 1.0);
          if WY <= 0.0 then Continue;
          for SX := SX0 to SX1 - 1 do
          begin
            WX := Min(X1, SX + 1.0) - Max(X0, SX * 1.0);
            if WX <= 0.0 then Continue;
            Wgt := WX * WY;
            SrcIdx := (SY * W + SX) * 4;
            SA := Src[SrcIdx + 3] / 255.0;
            RSum := RSum + SrgbToLinByte(Src[SrcIdx]) * SA * Wgt;
            GSum := GSum + SrgbToLinByte(Src[SrcIdx + 1]) * SA * Wgt;
            BSum := BSum + SrgbToLinByte(Src[SrcIdx + 2]) * SA * Wgt;
            ASum := ASum + SA * Wgt;
            WSum := WSum + Wgt;
          end;
        end;

      DstIdx := (Y * NW + X) * 4;
      if (WSum > 0.0) and (ASum > 0.0001) then
      begin
        SA := ASum / WSum;
        OutBytes[DstIdx]     := LinToSrgbByte(RSum / ASum);
        OutBytes[DstIdx + 1] := LinToSrgbByte(GSum / ASum);
        OutBytes[DstIdx + 2] := LinToSrgbByte(BSum / ASum);
        OutBytes[DstIdx + 3] := Byte(Min(255, Max(0, Round(SA * 255.0))));
      end
      else
      begin
        OutBytes[DstIdx] := 0; OutBytes[DstIdx + 1] := 0;
        OutBytes[DstIdx + 2] := 0; OutBytes[DstIdx + 3] := 0;
      end;
    end;
  end;
  Result := True;
end;

end.
