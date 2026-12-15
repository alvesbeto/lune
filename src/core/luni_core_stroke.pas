unit luni_core_stroke;

{$mode objfpc}{$H+}

{ StrokeStyle + CPU expand_stroke (caps, joins, dash) — parity with crates/rune-core/src/shape/stroke.rs. }

interface

uses
  SysUtils, Math, luni_stroke_tri, luni_stroke_expand;

type
  TStrokePoint = luni_stroke_tri.TPt;
  TStrokePointArr = luni_stroke_tri.TPtArr;
  TStrokeTriArr = luni_stroke_tri.TTriArr;
  TStrokeCap = luni_stroke_expand.TLineCap;
  TStrokeJoin = luni_stroke_expand.TLineJoin;
  TSingleArr = array of Single;

  TStrokeStyle = record
    Cap: TStrokeCap;
    Join: TStrokeJoin;
    MiterLimit: Single;
    Dash: array of Single;
    DashOffset: Single;
  end;

function StrokeStyleNew: TStrokeStyle;
function StrokeWithCap(const S: TStrokeStyle; Cap: TStrokeCap): TStrokeStyle;
function StrokeWithJoin(const S: TStrokeStyle; Join: TStrokeJoin): TStrokeStyle;
function StrokeWithMiterLimit(const S: TStrokeStyle; Limit: Single): TStrokeStyle;
function StrokeWithDashArray(const S: TStrokeStyle; const Raw: array of Single): TStrokeStyle;
function StrokeWithDashOffset(const S: TStrokeStyle; Offset: Single): TStrokeStyle;
function StrokeIsDashed(const S: TStrokeStyle): Boolean;
function NormalizeDashArray(const Raw: array of Single): TSingleArr;

function ExpandStyledStroke(const Points: array of TStrokePoint; Closed: Boolean; Width: Single;
  const Style: TStrokeStyle; out Verts: TStrokePointArr; out Tris: TStrokeTriArr): Boolean;
function StrokeMeshArea(const Verts: TStrokePointArr; const Tris: TStrokeTriArr): Double;
function StrokeHitsAt(const Verts: TStrokePointArr; const Tris: TStrokeTriArr; X, Y: Single): Integer;

implementation

const
  MAX_STROKE_DASH_VALUE = 1048576.0;
  MAX_STROKE_DASH_ARRAY = luni_stroke_expand.MAX_STROKE_DASH_ARRAY;

function StrokeStyleNew: TStrokeStyle;
begin
  Result.Cap := lcRound;
  Result.Join := ljRound;
  Result.MiterLimit := DEFAULT_MITER_LIMIT;
  SetLength(Result.Dash, 0);
  Result.DashOffset := 0;
end;

function NormalizeDashArray(const Raw: array of Single): TSingleArr;
var
  EvenLen, I: Integer;
  Sum: Double;
begin
  SetLength(Result, 0);
  if (Length(Raw) = 0) or (Length(Raw) > MAX_STROKE_DASH_ARRAY) then Exit;
  if (Length(Raw) mod 2) = 0 then EvenLen := Length(Raw) else EvenLen := Length(Raw) * 2;
  if EvenLen > MAX_STROKE_DASH_ARRAY then Exit;
  Sum := 0;
  for I := 0 to High(Raw) do
  begin
    if (IsNaN(Raw[I])) or (IsInfinite(Raw[I])) or (Raw[I] < 0) then Exit;
    Sum := Sum + Min(Raw[I], MAX_STROKE_DASH_VALUE);
  end;
  if (IsNaN(Sum)) or (IsInfinite(Sum)) or (Sum <= 0) then Exit;
  SetLength(Result, EvenLen);
  for I := 0 to High(Raw) do Result[I] := Min(Raw[I], MAX_STROKE_DASH_VALUE);
  if (Length(Raw) mod 2) <> 0 then
    for I := 0 to High(Raw) do Result[Length(Raw) + I] := Result[I];
  for I := 0 to (Length(Result) div 2) - 1 do
    if Result[I * 2 + 1] <> 0 then Exit;
  SetLength(Result, 0);
end;

function StrokeWithCap(const S: TStrokeStyle; Cap: TStrokeCap): TStrokeStyle;
begin Result := S; Result.Cap := Cap; end;

function StrokeWithJoin(const S: TStrokeStyle; Join: TStrokeJoin): TStrokeStyle;
begin Result := S; Result.Join := Join; end;

function StrokeWithMiterLimit(const S: TStrokeStyle; Limit: Single): TStrokeStyle;
begin
  Result := S;
  if (IsNaN(Limit)) or (IsInfinite(Limit)) then Result.MiterLimit := DEFAULT_MITER_LIMIT
  else if Limit < 1 then Result.MiterLimit := 1
  else if Limit > MAX_MITER_LIMIT then Result.MiterLimit := MAX_MITER_LIMIT
  else Result.MiterLimit := Limit;
end;

function StrokeWithDashArray(const S: TStrokeStyle; const Raw: array of Single): TStrokeStyle;
begin
  Result := S;
  Result.Dash := NormalizeDashArray(Raw);
end;

function StrokeWithDashOffset(const S: TStrokeStyle; Offset: Single): TStrokeStyle;
begin
  Result := S;
  if (IsNaN(Offset)) or (IsInfinite(Offset)) then Result.DashOffset := 0
  else Result.DashOffset := Offset;
end;

function StrokeIsDashed(const S: TStrokeStyle): Boolean;
begin Result := Length(S.Dash) > 0; end;

function ExpandStyledStroke(const Points: array of TStrokePoint; Closed: Boolean; Width: Single;
  const Style: TStrokeStyle; out Verts: TStrokePointArr; out Tris: TStrokeTriArr): Boolean;
begin
  Result := ExpandStroke(Points, Closed, Width, Style.Cap, Style.Join, Style.MiterLimit,
    Style.Dash, Style.DashOffset, Verts, Tris);
end;

function StrokeMeshArea(const Verts: TStrokePointArr; const Tris: TStrokeTriArr): Double;
begin
  Result := MeshArea(Verts, Tris);
end;

function StrokeHitsAt(const Verts: TStrokePointArr; const Tris: TStrokeTriArr; X, Y: Single): Integer;
begin
  Result := HitsAt(Verts, Tris, X, Y);
end;

end.