unit luni_render_types;

{$mode objfpc}{$H+}

{ Port of crates/rune/src/render/instance.rs ABI types for Luni.
  128-byte uber-quad instance shared between CPU reference rasterizer (luni_ref)
  and GPU backends. }

interface

uses
  luni_core_color, luni_image_place;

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

end.
