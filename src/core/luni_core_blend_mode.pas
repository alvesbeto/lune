unit luni_core_blend_mode;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/blend_mode.rs — premultiplied Porter-Duff / CSS blend modes. }

interface

uses
  SysUtils, Math;

const
  BLEND_MODE_COUNT = 10;
  ROUND_MAGIC_U8   = 12582912.0; { 1.5 * 2^23, GPU UNORM8 rounding }

type
  TBlendMode = (
    bmNormal = 0,
    bmPlusLighter = 1,
    bmMultiply = 2,
    bmScreen = 3,
    bmDarken = 4,
    bmLighten = 5,
    bmDstOver = 6,
    bmSrcAtop = 7,
    bmDstOut = 8,
    bmXor = 9
  );

  TBlendDissolve = (
    bdSourceOver = 0,
    bdPlusLighter = 1
  );

  TPremulRgba = array[0..3] of Single;
  TBgraU8 = array[0..3] of Byte;

function BlendModeFromName(const S: string; out Mode: TBlendMode): Boolean;
function BlendModeAsU8(Mode: TBlendMode): Byte;
function BlendModeFromU8(Raw: Byte; out Mode: TBlendMode): Boolean;
function BlendModeIsNormal(Mode: TBlendMode): Boolean;
function BlendModePreservesTransparentSource(Mode: TBlendMode): Boolean;
function BlendModeName(Mode: TBlendMode): string;
function BlendModeFromDissolve(B: TBlendDissolve): TBlendMode;

function BlendPremulF32(Mode: TBlendMode; const Src, Dst: TPremulRgba): TPremulRgba;
function BlendPremulUnorm(Mode: TBlendMode; const Src, Dst: TPremulRgba): TPremulRgba;
procedure BlendBgraU8(Mode: TBlendMode; var DstBgra: TBgraU8; const SrcRgba: TPremulRgba);

implementation

function IsFiniteF(V: Single): Boolean; inline;
begin
  Result := not (IsNan(V) or IsInfinite(V));
end;

function Clamp01(V: Single): Single; inline;
begin
  if V < 0.0 then Result := 0.0
  else if V > 1.0 then Result := 1.0
  else Result := V;
end;

function Finite01(V: Single): Single; inline;
begin
  if not IsFiniteF(V) then Result := 0.0
  else Result := Clamp01(V);
end;

function QuantizeU8(V: Single): Byte; inline;
type
  TSingleBits = record
    case Byte of
      0: (F: Single);
      1: (U: LongWord);
  end;
var
  Cl: Single;
  B: TSingleBits;
begin
  if not IsFiniteF(V) then Exit(0);
  Cl := V;
  if Cl < 0.0 then Cl := 0.0
  else if Cl > 255.0 then Cl := 255.0;
  B.F := Cl + ROUND_MAGIC_U8;
  Result := Byte(B.U and $FF);
end;

function StepsU8(V: Single): Single; inline;
var
  S: Single;
begin
  if not IsFiniteF(V) then Exit(0.0);
  S := Clamp01(V) * 255.0;
  if S < 0.0 then S := 0.0
  else if S > 255.0 then S := 255.0;
  Result := (S + ROUND_MAGIC_U8) - ROUND_MAGIC_U8;
end;

function BlendModeFromName(const S: string; out Mode: TBlendMode): Boolean;
begin
  case LowerCase(Trim(S)) of
    'normal': Mode := bmNormal;
    'plus-lighter': Mode := bmPlusLighter;
    'multiply': Mode := bmMultiply;
    'screen': Mode := bmScreen;
    'darken': Mode := bmDarken;
    'lighten': Mode := bmLighten;
    'dst-over': Mode := bmDstOver;
    'src-atop': Mode := bmSrcAtop;
    'dst-out': Mode := bmDstOut;
    'xor': Mode := bmXor;
  else
    Exit(False);
  end;
  Result := True;
end;

function BlendModeAsU8(Mode: TBlendMode): Byte;
begin
  Result := Byte(Ord(Mode));
end;

function BlendModeFromU8(Raw: Byte; out Mode: TBlendMode): Boolean;
begin
  if Raw > Ord(High(TBlendMode)) then Exit(False);
  Mode := TBlendMode(Raw);
  Result := True;
end;

function BlendModeIsNormal(Mode: TBlendMode): Boolean;
begin
  Result := Mode = bmNormal;
end;

function BlendModePreservesTransparentSource(Mode: TBlendMode): Boolean;
begin
  Result := Mode <> bmDarken;
end;

function BlendModeName(Mode: TBlendMode): string;
begin
  case Mode of
    bmNormal: Result := 'normal';
    bmPlusLighter: Result := 'plus-lighter';
    bmMultiply: Result := 'multiply';
    bmScreen: Result := 'screen';
    bmDarken: Result := 'darken';
    bmLighten: Result := 'lighten';
    bmDstOver: Result := 'dst-over';
    bmSrcAtop: Result := 'src-atop';
    bmDstOut: Result := 'dst-out';
    bmXor: Result := 'xor';
  else
    Result := 'normal';
  end;
end;

function BlendModeFromDissolve(B: TBlendDissolve): TBlendMode;
begin
  if B = bdPlusLighter then Result := bmPlusLighter
  else Result := bmNormal;
end;

function BlendPremulF32(Mode: TBlendMode; const Src, Dst: TPremulRgba): TPremulRgba;
var
  Sr, Sg, Sb, Sa, Dr, Dg, Db, Da, InvSa, InvDa: Single;
begin
  Sr := Src[0]; Sg := Src[1]; Sb := Src[2]; Sa := Src[3];
  Dr := Dst[0]; Dg := Dst[1]; Db := Dst[2]; Da := Dst[3];
  InvSa := 1.0 - Sa;
  InvDa := 1.0 - Da;
  case Mode of
    bmNormal:
      begin
        Result[0] := Sr + Dr * InvSa;
        Result[1] := Sg + Dg * InvSa;
        Result[2] := Sb + Db * InvSa;
        Result[3] := Sa + Da * InvSa;
      end;
    bmPlusLighter:
      begin
        Result[0] := Sr + Dr;
        Result[1] := Sg + Dg;
        Result[2] := Sb + Db;
        Result[3] := Sa + Da;
      end;
    bmMultiply:
      begin
        Result[0] := Sr * Dr + Dr * InvSa;
        Result[1] := Sg * Dg + Dg * InvSa;
        Result[2] := Sb * Db + Db * InvSa;
        Result[3] := Sa + Da * InvSa;
      end;
    bmScreen:
      begin
        Result[0] := Sr + Dr * (1.0 - Sr);
        Result[1] := Sg + Dg * (1.0 - Sg);
        Result[2] := Sb + Db * (1.0 - Sb);
        Result[3] := Sa + Da * InvSa;
      end;
    bmDarken:
      begin
        Result[0] := Min(Sr, Dr);
        Result[1] := Min(Sg, Dg);
        Result[2] := Min(Sb, Db);
        Result[3] := Sa + Da * InvSa;
      end;
    bmLighten:
      begin
        Result[0] := Max(Sr, Dr);
        Result[1] := Max(Sg, Dg);
        Result[2] := Max(Sb, Db);
        Result[3] := Sa + Da * InvSa;
      end;
    bmDstOver:
      begin
        Result[0] := Sr * InvDa + Dr;
        Result[1] := Sg * InvDa + Dg;
        Result[2] := Sb * InvDa + Db;
        Result[3] := Sa * InvDa + Da;
      end;
    bmSrcAtop:
      begin
        Result[0] := Sr * Da + Dr * InvSa;
        Result[1] := Sg * Da + Dg * InvSa;
        Result[2] := Sb * Da + Db * InvSa;
        Result[3] := Da;
      end;
    bmDstOut:
      begin
        Result[0] := Dr * InvSa;
        Result[1] := Dg * InvSa;
        Result[2] := Db * InvSa;
        Result[3] := Da * InvSa;
      end;
    bmXor:
      begin
        Result[0] := Sr * InvDa + Dr * InvSa;
        Result[1] := Sg * InvDa + Dg * InvSa;
        Result[2] := Sb * InvDa + Db * InvSa;
        Result[3] := Sa * InvDa + Da * InvSa;
      end;
  end;
end;

function BlendPremulUnorm(Mode: TBlendMode; const Src, Dst: TPremulRgba): TPremulRgba;
var
  S, D, Out: TPremulRgba;
  I: Integer;
begin
  for I := 0 to 3 do
  begin
    S[I] := Finite01(Src[I]);
    D[I] := Finite01(Dst[I]);
  end;
  Out := BlendPremulF32(Mode, S, D);
  for I := 0 to 3 do
    Out[I] := Clamp01(Out[I]);
  Result := Out;
end;

procedure BlendBgraU8(Mode: TBlendMode; var DstBgra: TBgraU8; const SrcRgba: TPremulRgba);
var
  S: array[0..3] of Single;
  D: array[0..3] of Single;
  InvSa, DaN, InvDa: Single;
  Ch: Integer;
begin
  S[0] := StepsU8(SrcRgba[2]);
  S[1] := StepsU8(SrcRgba[1]);
  S[2] := StepsU8(SrcRgba[0]);
  S[3] := StepsU8(SrcRgba[3]);
  D[0] := DstBgra[0];
  D[1] := DstBgra[1];
  D[2] := DstBgra[2];
  D[3] := DstBgra[3];
  InvSa := 1.0 - S[3] / 255.0;
  DaN := D[3] / 255.0;
  InvDa := 1.0 - DaN;
  case Mode of
    bmNormal:
      for Ch := 0 to 3 do
        DstBgra[Ch] := QuantizeU8(S[Ch] + D[Ch] * InvSa);
    bmPlusLighter:
      for Ch := 0 to 3 do
        DstBgra[Ch] := QuantizeU8(S[Ch] + D[Ch]);
    bmMultiply:
      begin
        for Ch := 0 to 2 do
          DstBgra[Ch] := QuantizeU8(S[Ch] * (D[Ch] / 255.0) + D[Ch] * InvSa);
        DstBgra[3] := QuantizeU8(S[3] + D[3] * InvSa);
      end;
    bmScreen:
      begin
        for Ch := 0 to 2 do
          DstBgra[Ch] := QuantizeU8(S[Ch] + D[Ch] * (1.0 - S[Ch] / 255.0));
        DstBgra[3] := QuantizeU8(S[3] + D[3] * InvSa);
      end;
    bmDarken:
      begin
        for Ch := 0 to 2 do
          DstBgra[Ch] := QuantizeU8(Min(S[Ch], D[Ch]));
        DstBgra[3] := QuantizeU8(S[3] + D[3] * InvSa);
      end;
    bmLighten:
      begin
        for Ch := 0 to 2 do
          DstBgra[Ch] := QuantizeU8(Max(S[Ch], D[Ch]));
        DstBgra[3] := QuantizeU8(S[3] + D[3] * InvSa);
      end;
    bmDstOver:
      for Ch := 0 to 3 do
        DstBgra[Ch] := QuantizeU8(S[Ch] * InvDa + D[Ch]);
    bmSrcAtop:
      begin
        for Ch := 0 to 2 do
          DstBgra[Ch] := QuantizeU8(S[Ch] * DaN + D[Ch] * InvSa);
      end;
    bmDstOut:
      for Ch := 0 to 3 do
        DstBgra[Ch] := QuantizeU8(D[Ch] * InvSa);
    bmXor:
      for Ch := 0 to 3 do
        DstBgra[Ch] := QuantizeU8(S[Ch] * InvDa + D[Ch] * InvSa);
  end;
end;

end.