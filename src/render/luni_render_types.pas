unit luni_render_types;

{$mode objfpc}{$H+}

{ Port of crates/rune/src/render/instance.rs ABI types for Luni.
  128-byte uber-quad instance shared between CPU reference rasterizer (luni_ref)
  and GPU backends. }

interface

uses
  Math, luni_core_color, luni_core_blend_mode, luni_image_place;

type
  TLuniKind = (
    lkRect = 0,
    lkShadow = 1,
    lkGlyph = 2,
    lkInset = 3,
    lkGradient = 4,
    lkSegment = 5,
    lkTriangle = 6,
    lkImage = 7,
    lkLayer = 8,
    lkLayerEnd = 9,
    lkDashed = 10,
    lkRadial = 11,
    lkEffect = 12,
    lkBackdropBlur = 13
  );

  { 32-byte uniform block matching rune::render::Globals }
  TLuniGlobals = packed record
    Viewport: array[0..1] of Single;
    Pad: array[0..1] of Single;
    Flags: array[0..3] of Single;
  end;

  { 128-byte uber-quad instance in device pixels (8 x vec4) }
  TLuniInstance = packed record
    Rect:   array[0..3] of Single;   { x, y, w, h }
    Radii:  array[0..3] of Single;   { tl, tr, br, bl }
    Fill:   array[0..3] of Single;   { premultiplied RGBA }
    Border: array[0..3] of Single;   { premultiplied RGBA or payload }
    Params: array[0..3] of Single;   { border_w/filter, kind, sigma/atlas_flag, border_over/coverage }
    Uv:     array[0..3] of Single;   { gradient bottom / atlas uv / dash / glyph code }
    Clip:   array[0..3] of Single;   { x0, y0, x1, y1 }
    Fade:   array[0..3] of LongWord; { packed fade/clip flags }
  end;

  TLuniInstanceArray = array of TLuniInstance;

function MakeRectInstance(X, Y, W, H, Radius: Single; const Fill, Border: TColorLuni;
  BorderW: Single; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function MakeShadowInstance(X, Y, W, H, Radius, Sigma: Single; const Color: TColorLuni;
  ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function MakeGradientInstance(X, Y, W, H, Radius: Single; const TopFill, BottomFill, Border: TColorLuni;
  BorderW: Single; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function MakeGlyphInstance(X, Y, W, H: Single; CodePoint: LongWord; const Color: TColorLuni;
  ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function MakeAtlasGlyphInstance(X, Y, W, H, AtlasX, AtlasY, AtlasW, AtlasH: Single;
  const Color: TColorLuni; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function MakeImageInstance(X, Y, W, H, Radius: Single; AtlasSlotIdx: Integer;
  AtlasX, AtlasY, AtlasW, AtlasH: Single; Filter: TImageFilter; Opacity: Single;
  ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function MakeInsetShadowInstance(X, Y, W, H, Radius, OffsetX, OffsetY, Sigma, Spread: Single;
  const Color: TColorLuni; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function MakeSegmentInstance(AX, AY, BX, BY, Width: Single; RoundCap: Boolean;
  const Color: TColorLuni; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function MakeTriangleInstance(AX, AY, BX, BY, CX, CY: Single; AaMask: LongWord;
  const Color: TColorLuni; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function MakeDashedBorderInstance(X, Y, W, H, Radius, BorderW, Dash, Gap, Phase: Single;
  const TopColor, BottomColor: TColorLuni; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function MakeRadialGradientInstance(X, Y, W, H, Radius, CenterX, CenterY, RadiusX, RadiusY: Single;
  Mode: Integer; AngleRad: Single; const C0, C1: TColorLuni;
  ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
function InstanceLayerBlendMode(const Inst: TLuniInstance): TBlendMode;
function InstanceLayerOpacity(const Inst: TLuniInstance): Single;
function MakeLayerStartInstance(X, Y, W, H, Opacity, AngleRad, PivotX, PivotY: Single;
  ClipX0, ClipY0, ClipX1, ClipY1: Single; BlendMode: TBlendMode = bmNormal): TLuniInstance;
function MakeLayerEndInstance: TLuniInstance;
function MakeBackdropBlurInstance(X, Y, W, H, Radius, Sigma: Single; const Tint: TColorLuni;
  ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;

implementation

function MakeRectInstance(X, Y, W, H, Radius: Single; const Fill, Border: TColorLuni;
  BorderW: Single; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF, PB: TVec4f;
begin
  Assert(SizeOf(TLuniInstance) = 128, 'TLuniInstance must be 128 bytes');
  Assert(SizeOf(TLuniGlobals) = 32, 'TLuniGlobals must be 32 bytes');
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  Result.Radii[0] := Radius; Result.Radii[1] := Radius; Result.Radii[2] := Radius; Result.Radii[3] := Radius;
  PF := ColorPremul(Fill, 1.0);
  PB := ColorPremul(Border, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Border[0] := PB[0]; Result.Border[1] := PB[1]; Result.Border[2] := PB[2]; Result.Border[3] := PB[3];
  Result.Params[0] := BorderW;
  Result.Params[1] := Ord(lkRect);
  Result.Params[2] := 0.0;
  Result.Params[3] := 1.0;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeShadowInstance(X, Y, W, H, Radius, Sigma: Single; const Color: TColorLuni;
  ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF: TVec4f;
begin
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  Result.Radii[0] := Radius; Result.Radii[1] := Radius; Result.Radii[2] := Radius; Result.Radii[3] := Radius;
  PF := ColorPremul(Color, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Params[1] := Ord(lkShadow);
  Result.Params[2] := Sigma;
  Result.Params[3] := 1.0;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeGradientInstance(X, Y, W, H, Radius: Single; const TopFill, BottomFill, Border: TColorLuni;
  BorderW: Single; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF, PBot, PB: TVec4f;
begin
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  Result.Radii[0] := Radius; Result.Radii[1] := Radius; Result.Radii[2] := Radius; Result.Radii[3] := Radius;
  PF := ColorPremul(TopFill, 1.0);
  PBot := ColorPremul(BottomFill, 1.0);
  PB := ColorPremul(Border, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Uv[0] := PBot[0]; Result.Uv[1] := PBot[1]; Result.Uv[2] := PBot[2]; Result.Uv[3] := PBot[3];
  Result.Border[0] := PB[0]; Result.Border[1] := PB[1]; Result.Border[2] := PB[2]; Result.Border[3] := PB[3];
  Result.Params[0] := BorderW;
  Result.Params[1] := Ord(lkGradient);
  Result.Params[2] := 0.0;
  Result.Params[3] := 1.0;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeGlyphInstance(X, Y, W, H: Single; CodePoint: LongWord; const Color: TColorLuni;
  ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF: TVec4f;
begin
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  PF := ColorPremul(Color, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Params[1] := Ord(lkGlyph);
  Result.Params[2] := 0.0;
  Result.Params[3] := 1.0;
  Result.Uv[0] := CodePoint;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeAtlasGlyphInstance(X, Y, W, H, AtlasX, AtlasY, AtlasW, AtlasH: Single;
  const Color: TColorLuni; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF: TVec4f;
begin
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  PF := ColorPremul(Color, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Params[1] := Ord(lkGlyph);
  Result.Params[2] := 1.0;
  Result.Params[3] := 1.0;
  Result.Uv[0] := AtlasX; Result.Uv[1] := AtlasY; Result.Uv[2] := AtlasW; Result.Uv[3] := AtlasH;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeImageInstance(X, Y, W, H, Radius: Single; AtlasSlotIdx: Integer;
  AtlasX, AtlasY, AtlasW, AtlasH: Single; Filter: TImageFilter; Opacity: Single;
  ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
begin
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  Result.Radii[0] := Radius; Result.Radii[1] := Radius; Result.Radii[2] := Radius; Result.Radii[3] := Radius;
  Result.Fill[3] := Opacity;
  Result.Border[0] := AtlasSlotIdx;
  Result.Params[0] := Ord(Filter);
  Result.Params[1] := Ord(lkImage);
  Result.Params[3] := 1.0;
  Result.Uv[0] := AtlasX; Result.Uv[1] := AtlasY; Result.Uv[2] := AtlasW; Result.Uv[3] := AtlasH;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeInsetShadowInstance(X, Y, W, H, Radius, OffsetX, OffsetY, Sigma, Spread: Single;
  const Color: TColorLuni; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF: TVec4f;
begin
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  Result.Radii[0] := Radius; Result.Radii[1] := Radius; Result.Radii[2] := Radius; Result.Radii[3] := Radius;
  PF := ColorPremul(Color, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Params[0] := Spread;
  Result.Params[1] := Ord(lkInset);
  Result.Params[2] := Max(0.0, Sigma);
  Result.Params[3] := 1.0;
  Result.Uv[0] := OffsetX;
  Result.Uv[1] := OffsetY;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeSegmentInstance(AX, AY, BX, BY, Width: Single; RoundCap: Boolean;
  const Color: TColorLuni; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF: TVec4f;
  HW, Pad, MinX, MinY, MaxX, MaxY: Single;
begin
  Result := Default(TLuniInstance);
  HW := Max(0.05, Width * 0.5);
  Pad := HW + 2.0;
  MinX := Min(AX, BX) - Pad;
  MinY := Min(AY, BY) - Pad;
  MaxX := Max(AX, BX) + Pad;
  MaxY := Max(AY, BY) + Pad;
  Result.Rect[0] := MinX; Result.Rect[1] := MinY;
  Result.Rect[2] := Max(1.0, MaxX - MinX);
  Result.Rect[3] := Max(1.0, MaxY - MinY);
  Result.Radii[0] := AX; Result.Radii[1] := AY;
  Result.Radii[2] := BX; Result.Radii[3] := BY;
  PF := ColorPremul(Color, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Params[0] := HW;
  Result.Params[1] := Ord(lkSegment);
  if RoundCap then Result.Params[2] := 1.0 else Result.Params[2] := 0.0;
  Result.Params[3] := 1.0;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeTriangleInstance(AX, AY, BX, BY, CX, CY: Single; AaMask: LongWord;
  const Color: TColorLuni; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF: TVec4f;
  MinX, MinY, MaxX, MaxY: Single;
begin
  Result := Default(TLuniInstance);
  MinX := Min(AX, Min(BX, CX)) - 1.5;
  MinY := Min(AY, Min(BY, CY)) - 1.5;
  MaxX := Max(AX, Max(BX, CX)) + 1.5;
  MaxY := Max(AY, Max(BY, CY)) + 1.5;
  Result.Rect[0] := MinX; Result.Rect[1] := MinY;
  Result.Rect[2] := Max(1.0, MaxX - MinX);
  Result.Rect[3] := Max(1.0, MaxY - MinY);
  Result.Radii[0] := AX; Result.Radii[1] := AY;
  Result.Radii[2] := BX; Result.Radii[3] := BY;
  Result.Uv[0] := CX; Result.Uv[1] := CY;
  PF := ColorPremul(Color, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Params[0] := AaMask and 7;
  Result.Params[1] := Ord(lkTriangle);
  Result.Params[2] := 0.0;
  Result.Params[3] := 1.0;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeDashedBorderInstance(X, Y, W, H, Radius, BorderW, Dash, Gap, Phase: Single;
  const TopColor, BottomColor: TColorLuni; ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF, PB: TVec4f;
begin
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  Result.Radii[0] := Radius; Result.Radii[1] := Radius; Result.Radii[2] := Radius; Result.Radii[3] := Radius;
  PF := ColorPremul(TopColor, 1.0);
  PB := ColorPremul(BottomColor, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Border[0] := PB[0]; Result.Border[1] := PB[1]; Result.Border[2] := PB[2]; Result.Border[3] := PB[3];
  Result.Params[0] := Max(0.5, BorderW);
  Result.Params[1] := Ord(lkDashed);
  Result.Params[2] := 0.5;
  Result.Params[3] := 1.0;
  Result.Uv[0] := Max(1.0, Dash);
  Result.Uv[1] := Max(1.0, Gap);
  Result.Uv[2] := Phase;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeRadialGradientInstance(X, Y, W, H, Radius, CenterX, CenterY, RadiusX, RadiusY: Single;
  Mode: Integer; AngleRad: Single; const C0, C1: TColorLuni;
  ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF, PB: TVec4f;
  DX, DY, ScaleLen: Single;
begin
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  Result.Radii[0] := Radius; Result.Radii[1] := Radius; Result.Radii[2] := Radius; Result.Radii[3] := Radius;
  PF := ColorPremul(C0, 1.0);
  PB := ColorPremul(C1, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Border[0] := PB[0]; Result.Border[1] := PB[1]; Result.Border[2] := PB[2]; Result.Border[3] := PB[3];
  Result.Params[0] := 0.0;
  Result.Params[1] := Ord(lkRadial);
  Result.Params[2] := 0.5;
  Result.Params[3] := 1.0;
  if Mode = 1 then
  begin
    { Radial: Center relative to rect, RX/RY > 0 }
    Result.Uv[0] := CenterX;
    Result.Uv[1] := CenterY;
    Result.Uv[2] := Max(1.0, RadiusX);
    Result.Uv[3] := Max(1.0, RadiusY);
  end
  else if Mode = 2 then
  begin
    { Conic: Uv[2] < 0, Uv[3] = from angle radians }
    Result.Uv[0] := CenterX;
    Result.Uv[1] := CenterY;
    Result.Uv[2] := -1.0;
    Result.Uv[3] := AngleRad;
  end
  else
  begin
    { Angled linear: Uv[2] = 0, Uv[0..1] = unit projection scaled across box }
    ScaleLen := Max(1.0, Abs(W * Cos(AngleRad)) + Abs(H * Sin(AngleRad)));
    DX := Cos(AngleRad) / ScaleLen;
    DY := Sin(AngleRad) / ScaleLen;
    Result.Uv[0] := DX;
    Result.Uv[1] := DY;
    Result.Uv[2] := 0.0;
    Result.Uv[3] := 0.0;
  end;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function InstanceLayerBlendMode(const Inst: TLuniInstance): TBlendMode;
var
  Flags: LongWord;
  Raw: Byte;
begin
  Result := bmNormal;
  if Round(Inst.Params[1]) <> Ord(lkLayer) then Exit;
  Flags := Trunc(Inst.Params[0]);
  if (Inst.Params[0] < 0.0) or (Inst.Params[0] > 65535.0) or (Frac(Inst.Params[0]) <> 0.0) then
    Exit;
  Raw := Byte(Flags shr 1);
  if not BlendModeFromU8(Raw, Result) then
    Result := bmNormal;
end;

function InstanceLayerOpacity(const Inst: TLuniInstance): Single;
begin
  if Round(Inst.Params[1]) <> Ord(lkLayer) then
    Exit(1.0);
  if Inst.Fill[3] > 0.0 then
    Result := Inst.Fill[3]
  else
    Result := EnsureRange(Inst.Params[0], 0.0, 1.0);
end;

function MakeLayerStartInstance(X, Y, W, H, Opacity, AngleRad, PivotX, PivotY: Single;
  ClipX0, ClipY0, ClipX1, ClipY1: Single; BlendMode: TBlendMode = bmNormal): TLuniInstance;
var
  Flags: LongWord;
  Op: Single;
begin
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  Result.Border[0] := 1.0;
  Result.Border[1] := AngleRad;
  Result.Border[2] := PivotX;
  Result.Border[3] := PivotY;
  Op := EnsureRange(Opacity, 0.0, 1.0);
  Result.Fill[3] := Op;
  Flags := (LongWord(BlendModeAsU8(BlendMode)) shl 1);
  Result.Params[0] := Flags;
  Result.Params[1] := Ord(lkLayer);
  Result.Params[2] := 0.5;
  Result.Params[3] := 1.0;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

function MakeLayerEndInstance: TLuniInstance;
begin
  Result := Default(TLuniInstance);
  Result.Params[1] := Ord(lkLayerEnd);
end;

function MakeBackdropBlurInstance(X, Y, W, H, Radius, Sigma: Single; const Tint: TColorLuni;
  ClipX0, ClipY0, ClipX1, ClipY1: Single): TLuniInstance;
var
  PF: TVec4f;
begin
  Result := Default(TLuniInstance);
  Result.Rect[0] := X; Result.Rect[1] := Y; Result.Rect[2] := W; Result.Rect[3] := H;
  Result.Radii[0] := Radius; Result.Radii[1] := Radius; Result.Radii[2] := Radius; Result.Radii[3] := Radius;
  PF := ColorPremul(Tint, 1.0);
  Result.Fill[0] := PF[0]; Result.Fill[1] := PF[1]; Result.Fill[2] := PF[2]; Result.Fill[3] := PF[3];
  Result.Params[0] := Max(1.0, Sigma);
  Result.Params[1] := Ord(lkBackdropBlur);
  Result.Params[2] := 0.5;
  Result.Params[3] := 1.0;
  Result.Clip[0] := ClipX0; Result.Clip[1] := ClipY0; Result.Clip[2] := ClipX1; Result.Clip[3] := ClipY1;
end;

end.
