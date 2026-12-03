unit luni_fx;

{$mode objfpc}{$H+}

{ Procedural shader-style surface effects and fills for Luni
  (ported from crates/rune-fx and rune-light concepts). Generates RGBA8 pixel
  buffers composable directly via LuniPixels(...) on both CPU and OpenGL backends.
  Zero LCL dependencies. }

interface

uses
  SysUtils, Math, luni_core_color, luni_image;

type
  TFxKind = (
    fxGlow,
    fxPulse,
    fxAurora,
    fxElectric,
    fxChecker,
    fxLinearWash,
    fxLight25D
  );

function RenderFxPixels(W, H: LongWord; TimeSec: Single; Kind: TFxKind;
  const Primary, Secondary: TColorLuni; LightX: Single = 0.35; LightY: Single = 0.25): TLuniPixels;

implementation

function Clamp01(V: Single): Single; inline;
begin
  if V < 0.0 then Result := 0.0
  else if V > 1.0 then Result := 1.0
  else Result := V;
end;

function ToByteCh(Lin: Single): Byte; inline;
begin
  Result := Round(Clamp01(SrgbEncode(Lin)) * 255.0);
end;

function RenderFxPixels(W, H: LongWord; TimeSec: Single; Kind: TFxKind;
  const Primary, Secondary: TColorLuni; LightX, LightY: Single): TLuniPixels;
var
  RGBA: array of Byte;
  X, Y, Off: LongWord;
  U, V, DX, DY, Dist, Wave, PulseF, Spec, Shade: Single;
  C: TColorLuni;
  Cell: Integer;
begin
  if (W = 0) or (H = 0) then
  begin
    SetLength(RGBA, 0);
    Exit(PixelsFromRGBA(0, 0, RGBA));
  end;
  SetLength(RGBA, W * H * 4);

  PulseF := 0.5 + 0.5 * Sin(TimeSec * 3.0);

  for Y := 0 to H - 1 do
  begin
    V := (Y + 0.5) / H;
    for X := 0 to W - 1 do
    begin
      U := (X + 0.5) / W;
      case Kind of
        fxGlow:
          begin
            DX := U - 0.5;
            DY := V - 0.5;
            Dist := Sqrt(DX * DX + DY * DY);
            Wave := Exp(-Dist * Dist * (8.0 + 3.0 * Sin(TimeSec * 2.0)));
            C := ColorMix(Secondary, Primary, Clamp01(Wave));
            C.A := Clamp01(Secondary.A + Wave * Primary.A);
          end;
        fxPulse:
          begin
            DX := U - 0.5;
            DY := V - 0.5;
            Dist := Sqrt(DX * DX + DY * DY);
            Wave := 0.5 + 0.5 * Cos(Dist * 18.0 - TimeSec * 6.0);
            Wave := Wave * Exp(-Dist * 2.5);
            C := ColorMix(Secondary, Primary, Clamp01(Wave * (0.65 + 0.35 * PulseF)));
          end;
        fxAurora:
          begin
            Wave := 0.5 + 0.5 * Sin(U * 5.0 + TimeSec * 1.4 + Cos(V * 3.2 - TimeSec * 0.9));
            C := ColorMix(Primary, Secondary, Clamp01(Wave * 0.8 + (1.0 - V) * 0.2));
          end;
        fxElectric:
          begin
            Wave := Abs(Sin((U * 8.0 + Sin(V * 10.0 + TimeSec * 4.0) * 0.6)));
            Wave := Power(1.0 - Clamp01(Wave), 6.0);
            C := ColorMix(Secondary, Primary, Clamp01(Wave));
          end;
        fxChecker:
          begin
            Cell := (X div 8 + Y div 8) and 1;
            if Cell = 0 then C := Primary else C := Secondary;
          end;
        fxLinearWash:
          C := ColorMix(Primary, Secondary, Clamp01(U * 0.65 + V * 0.35));
        fxLight25D:
          begin
            DX := U - LightX;
            DY := V - LightY;
            Dist := Sqrt(DX * DX + DY * DY);
            Shade := Clamp01(1.15 - Dist * 1.35);
            Spec := Power(Clamp01(1.0 - Dist * 2.2), 4.0) * 0.45;
            C := ColorMix(Secondary, Primary, Shade);
            C.R := Clamp01(C.R + Spec);
            C.G := Clamp01(C.G + Spec);
            C.B := Clamp01(C.B + Spec);
          end;
      end;

      Off := (Y * W + X) * 4;
      RGBA[Off + 0] := ToByteCh(C.R);
      RGBA[Off + 1] := ToByteCh(C.G);
      RGBA[Off + 2] := ToByteCh(C.B);
      RGBA[Off + 3] := Round(Clamp01(C.A) * 255.0);
    end;
  end;

  Result := PixelsFromRGBA(W, H, RGBA);
end;

end.
