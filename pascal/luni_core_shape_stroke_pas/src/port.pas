unit port;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math, fpjson, stroke_tri, stroke_expand;

type
  TSingleArr = array of Single;
  TStrokeStyle = record
    Cap: TLineCap;
    Join: TLineJoin;
    MiterLimit: Single;
    Dash: array of Single;
    DashOffset: Single;
  end;

function StrokeStyleNew: TStrokeStyle;
function StrokeWithCap(const S: TStrokeStyle; Cap: TLineCap): TStrokeStyle;
function StrokeWithJoin(const S: TStrokeStyle; Join: TLineJoin): TStrokeStyle;
function StrokeWithMiterLimit(const S: TStrokeStyle; Limit: Single): TStrokeStyle;
function StrokeWithDashArray(const S: TStrokeStyle; const Raw: array of Single): TStrokeStyle;
function StrokeWithDashOffset(const S: TStrokeStyle; Offset: Single): TStrokeStyle;
function StrokeIsDashed(const S: TStrokeStyle): Boolean;

function NormalizeDashArray(const Raw: array of Single): TSingleArr;

function StrokeProbeDashOddOne: TJSONObject;
function StrokeProbeDashSolidNeg: TJSONObject;
function StrokeProbeMiterNaN: Integer;
function StrokeProbeDashOffsetInf: Integer;
function StrokeProbeCapButtArea: Integer;
function StrokeProbeCapSquareArea: Integer;
function StrokeProbeDashHits: TJSONObject;
function StrokeProbeZeroDotButtTris: Integer;
function StrokeProbeJoinMiterTip: Integer;
function StrokeProbeJoinBevelTip: Integer;
function StrokeProbeJoinAreaOrder: TJSONObject;
function StrokeProbeMiterLimitLow: Integer;
function StrokeProbeMiterClip14: Integer;
function StrokeProbeClosedMiterCorner: Integer;
function StrokeProbeClosedDashWrap: TJSONObject;

implementation

const
  MAX_STROKE_DASH_VALUE = 1048576.0;
  MAX_STROKE_DASH_ARRAY = stroke_expand.MAX_STROKE_DASH_ARRAY;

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

function StrokeWithCap(const S: TStrokeStyle; Cap: TLineCap): TStrokeStyle;
begin Result := S; Result.Cap := Cap; end;

function StrokeWithJoin(const S: TStrokeStyle; Join: TLineJoin): TStrokeStyle;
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

function StrokeProbeDashOddOne: TJSONObject;
var
  D: array of Single;
  S: TStrokeStyle;
begin
  S := StrokeWithDashArray(StrokeStyleNew, [5.0]);
  D := S.Dash;
  Result := TJSONObject.Create;
  Result.Add('len', Length(D));
  Result.Add('a', Trunc(D[0] + 0.5));
  Result.Add('b', Trunc(D[1] + 0.5));
end;

function StrokeProbeDashSolidNeg: TJSONObject;
var
  S: TStrokeStyle;
begin
  S := StrokeWithDashArray(StrokeStyleNew, [-1.0, 2.0]);
  Result := TJSONObject.Create;
  Result.Add('dashed', StrokeIsDashed(S));
end;

function StrokeProbeMiterNaN: Integer;
var
  S: TStrokeStyle;
begin
  S := StrokeWithMiterLimit(StrokeStyleNew, NaN);
  Result := Trunc(S.MiterLimit);
end;

function StrokeProbeDashOffsetInf: Integer;
var
  S: TStrokeStyle;
begin
  S := StrokeWithDashOffset(StrokeStyleNew, Infinity);
  Result := Trunc(S.DashOffset);
end;

function Line1020Area(Cap: TLineCap): Integer;
var
  Pts: array[0..1] of TPt;
  V: TPtArr;
  T: TTriArr;
  S: TStrokeStyle;
  Ok: Boolean;
begin
  Pts[0].X := 10; Pts[0].Y := 20;
  Pts[1].X := 30; Pts[1].Y := 20;
  S := StrokeWithCap(StrokeStyleNew, Cap);
  Ok := ExpandStroke(Pts, False, 6, S.Cap, S.Join, S.MiterLimit, S.Dash, S.DashOffset, V, T);
  if not Ok then Exit(0);
  Result := Trunc(MeshArea(V, T) + 0.5);
end;

function StrokeProbeCapButtArea: Integer;
begin Result := Line1020Area(lcButt); end;

function StrokeProbeCapSquareArea: Integer;
begin Result := Line1020Area(lcSquare); end;

function StrokeProbeDashHits: TJSONObject;
var
  Pts: array[0..1] of TPt;
  V: TPtArr;
  T: TTriArr;
  S: TStrokeStyle;
  Da: array[0..1] of Single;
  Ok: Boolean;
begin
  Pts[0].X := 0; Pts[0].Y := 0;
  Pts[1].X := 18; Pts[1].Y := 0;
  Da[0] := 4; Da[1] := 2;
  S := StrokeWithCap(StrokeWithDashArray(StrokeStyleNew, Da), lcButt);
  Ok := ExpandStroke(Pts, False, 2, S.Cap, S.Join, S.MiterLimit, S.Dash, S.DashOffset, V, T);
  Result := TJSONObject.Create;
  if not Ok then
  begin
    Result.Add('x2', 0); Result.Add('x5', 0); Result.Add('x8', 0); Result.Add('x11', 0);
    Exit;
  end;
  Result.Add('x2', HitsAt(V, T, 2, 0));
  Result.Add('x5', HitsAt(V, T, 5, 0));
  Result.Add('x8', HitsAt(V, T, 8, 0));
  Result.Add('x11', HitsAt(V, T, 11, 0));
end;

function StrokeProbeZeroDotButtTris: Integer;
var
  Pts: array[0..1] of TPt;
  V: TPtArr;
  T: TTriArr;
  S: TStrokeStyle;
  Ok: Boolean;
begin
  Pts[0].X := 15; Pts[0].Y := 15;
  Pts[1] := Pts[0];
  S := StrokeWithCap(StrokeStyleNew, lcButt);
  Ok := ExpandStroke(Pts, False, 6, S.Cap, S.Join, S.MiterLimit, S.Dash, S.DashOffset, V, T);
  if not Ok then Exit(-1);
  Result := Length(T);
end;

function LeftTurnExpand(Join: TLineJoin; MiterLim: Single; out V: TPtArr; out T: TTriArr): Boolean;
var
  P: array[0..2] of TPt;
  NoDash: array of Single;
begin
  SetLength(NoDash, 0);
  P[0].X := 0; P[0].Y := 10;
  P[1].X := 20; P[1].Y := 10;
  P[2].X := 20; P[2].Y := 30;
  Result := ExpandStroke(P, False, 8, lcButt, Join, MiterLim, NoDash, 0, V, T);
end;

function StrokeProbeJoinMiterTip: Integer;
var
  V: TPtArr;
  T: TTriArr;
begin
  if not LeftTurnExpand(ljMiter, 4, V, T) then Exit(0);
  Result := HitsAt(V, T, 23.5, 6.5);
end;

function StrokeProbeJoinBevelTip: Integer;
var
  V: TPtArr;
  T: TTriArr;
begin
  if not LeftTurnExpand(ljBevel, 4, V, T) then Exit(-1);
  Result := HitsAt(V, T, 23.5, 6.5);
end;

function StrokeProbeJoinAreaOrder: TJSONObject;
var
  Vm, Vr, Vb: TPtArr;
  Tm, Tr, Tb: TTriArr;
  Am, Ar, Ab: Double;
begin
  LeftTurnExpand(ljMiter, 4, Vm, Tm);
  LeftTurnExpand(ljRound, 4, Vr, Tr);
  LeftTurnExpand(ljBevel, 4, Vb, Tb);
  Am := MeshArea(Vm, Tm);
  Ar := MeshArea(Vr, Tr);
  Ab := MeshArea(Vb, Tb);
  Result := TJSONObject.Create;
  Result.Add('bevel_lt_round', Ab < Ar);
  Result.Add('round_lt_miter', Ar < Am);
end;

function StrokeProbeMiterLimitLow: Integer;
var
  S: TStrokeStyle;
begin
  S := StrokeWithMiterLimit(StrokeStyleNew, 0.25);
  Result := Trunc(S.MiterLimit);
end;

function StrokeProbeMiterClip14: Integer;
var
  V: TPtArr;
  T: TTriArr;
begin
  if not LeftTurnExpand(ljMiter, 1.4, V, T) then Exit(-1);
  Result := HitsAt(V, T, 23.5, 6.5);
end;

function StrokeProbeClosedMiterCorner: Integer;
var
  P: array[0..3] of TPt;
  NoDash: array of Single;
  V: TPtArr;
  T: TTriArr;
begin
  SetLength(NoDash, 0);
  P[0].X := 0; P[0].Y := 0;
  P[1].X := 10; P[1].Y := 0;
  P[2].X := 10; P[2].Y := 10;
  P[3].X := 0; P[3].Y := 10;
  if not ExpandStroke(P, True, 4, lcButt, ljMiter, 4, NoDash, 0, V, T) then Exit(-1);
  if Length(T) = 0 then Exit(-2);
  Result := HitsAt(V, T, -1.5, -1.5);
end;

function StrokeProbeClosedDashWrap: TJSONObject;
var
  P: array[0..3] of TPt;
  Dash: array[0..1] of Single;
  V: TPtArr;
  T: TTriArr;
begin
  P[0].X := 0; P[0].Y := 0;
  P[1].X := 10; P[1].Y := 0;
  P[2].X := 10; P[2].Y := 10;
  P[3].X := 0; P[3].Y := 10;
  Dash[0] := 10;
  Dash[1] := 10;
  if not ExpandStroke(P, True, 4, lcButt, ljMiter, 4, Dash, 5, V, T) then
  begin
    Result := TJSONObject.Create;
    Result.Add('neg', -1);
    Exit;
  end;
  Result := TJSONObject.Create;
  Result.Add('neg', HitsAt(V, T, -1.5, -1.5));
  Result.Add('opp', HitsAt(V, T, 11.5, 11.5));
  Result.Add('gap', HitsAt(V, T, 10.0, 0.0));
end;

end.
