unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/shape/path.rs (polygon + rotated; SVG via parse delegated in src). }

interface

uses
  SysUtils, Math, fpjson;

type
  TPoint2f = record
    X, Y: Single;
  end;

  TSubpath = record
    Points: array of TPoint2f;
    Closed: Boolean;
  end;

  TFlattenedPath = record
    Subpaths: array of TSubpath;
  end;

function PathNew: TFlattenedPath;
function PathMoveTo(const P: TFlattenedPath; X, Y: Single): TFlattenedPath;
function PathPolygon(const P: TFlattenedPath; const Points: array of TPoint2f): TFlattenedPath;
function PathRotated(const P: TFlattenedPath; Radians: Single; PivotX, PivotY: Single): TFlattenedPath;

function PathSubpathCount(const P: TFlattenedPath): Integer;
function PathProbePolygonReplaceMove: TJSONObject;
function PathProbePolygonShort: Integer;
function PathProbePolygonTwo: TJSONObject;
function PathProbeRotated90: TJSONObject;
function PathProbeRotatedTiny: Boolean;

implementation

function PathNew: TFlattenedPath;
begin
  Result.Subpaths := nil;
end;

function PathLast(const P: TFlattenedPath): TPoint2f;
var
  N, M: Integer;
begin
  N := Length(P.Subpaths);
  if N = 0 then
  begin
    Result.X := 0;
    Result.Y := 0;
    Exit;
  end;
  M := Length(P.Subpaths[N - 1].Points);
  if M = 0 then
  begin
    Result.X := 0;
    Result.Y := 0;
    Exit;
  end;
  Result := P.Subpaths[N - 1].Points[M - 1];
end;

function PathMoveTo(const P: TFlattenedPath; X, Y: Single): TFlattenedPath;
var
  N: Integer;
  Pt: TPoint2f;
begin
  Result := P;
  N := Length(Result.Subpaths);
  if (N > 0) and (Length(Result.Subpaths[N - 1].Points) = 1) and
    (not Result.Subpaths[N - 1].Closed) then
  begin
    Result.Subpaths[N - 1].Points[0].X := X;
    Result.Subpaths[N - 1].Points[0].Y := Y;
    Exit;
  end;
  Pt.X := X;
  Pt.Y := Y;
  SetLength(Result.Subpaths, N + 1);
  Result.Subpaths[N].Points := [Pt];
  Result.Subpaths[N].Closed := False;
end;

function PathPolygon(const P: TFlattenedPath; const Points: array of TPoint2f): TFlattenedPath;
var
  N, I: Integer;
begin
  Result := P;
  if Length(Points) < 2 then Exit;
  N := Length(Result.Subpaths);
  if (N > 0) and (Length(Result.Subpaths[N - 1].Points) = 1) and
    (not Result.Subpaths[N - 1].Closed) then
    SetLength(Result.Subpaths, N - 1);
  N := Length(Result.Subpaths);
  SetLength(Result.Subpaths, N + 1);
  SetLength(Result.Subpaths[N].Points, Length(Points));
  for I := 0 to High(Points) do
    Result.Subpaths[N].Points[I] := Points[I];
  Result.Subpaths[N].Closed := True;
end;

function PathRotatePoint(Px, Py, PivotX, PivotY, SinA, CosA: Single): TPoint2f;
var
  Dx, Dy: Single;
begin
  Dx := Px - PivotX;
  Dy := Py - PivotY;
  Result.X := PivotX + CosA * Dx - SinA * Dy;
  Result.Y := PivotY + SinA * Dx + CosA * Dy;
end;

function PathRotated(const P: TFlattenedPath; Radians: Single; PivotX, PivotY: Single): TFlattenedPath;
var
  I, J: Integer;
  SinA, CosA: Single;
begin
  Result := P;
  if (IsNaN(Radians)) or (IsInfinite(Radians)) or (Abs(Radians) <= 1e-6) or
    (IsNaN(PivotX)) or (IsInfinite(PivotX)) or (IsNaN(PivotY)) or (IsInfinite(PivotY)) then
    Exit;
  SinA := Sin(Radians);
  CosA := Cos(Radians);
  for I := 0 to High(Result.Subpaths) do
    for J := 0 to High(Result.Subpaths[I].Points) do
      Result.Subpaths[I].Points[J] := PathRotatePoint(
        Result.Subpaths[I].Points[J].X, Result.Subpaths[I].Points[J].Y,
        PivotX, PivotY, SinA, CosA);
end;

function PathSubpathCount(const P: TFlattenedPath): Integer;
begin
  Result := Length(P.Subpaths);
end;

procedure SquarePts(X, Y, Size: Single; out Sq: array of TPoint2f);
begin
  Sq[0].X := X; Sq[0].Y := Y;
  Sq[1].X := X + Size; Sq[1].Y := Y;
  Sq[2].X := X + Size; Sq[2].Y := Y + Size;
  Sq[3].X := X; Sq[3].Y := Y + Size;
end;

function PathProbePolygonReplaceMove: TJSONObject;
var
  P: TFlattenedPath;
  Sq: array[0..3] of TPoint2f;
begin
  P := PathNew;
  P := PathMoveTo(P, 5, 5);
  SquarePts(0, 0, 10, Sq);
  P := PathPolygon(P, Sq);
  Result := TJSONObject.Create;
  Result.Add('subpaths', Length(P.Subpaths));
  Result.Add('closed', P.Subpaths[0].Closed);
  Result.Add('points', Length(P.Subpaths[0].Points));
  Result.Add('p0x', Trunc(P.Subpaths[0].Points[0].X + 0.5));
  Result.Add('p0y', Trunc(P.Subpaths[0].Points[0].Y + 0.5));
  Result.Add('p2x', Trunc(P.Subpaths[0].Points[2].X + 0.5));
  Result.Add('p2y', Trunc(P.Subpaths[0].Points[2].Y + 0.5));
end;

function PathProbePolygonShort: Integer;
var
  P: TFlattenedPath;
  One: array of TPoint2f;
begin
  P := PathNew;
  SetLength(One, 1);
  One[0].X := 1;
  One[0].Y := 1;
  P := PathPolygon(P, One);
  Result := Length(P.Subpaths);
end;

function PathProbePolygonTwo: TJSONObject;
var
  P: TFlattenedPath;
  Outer, Inner: array[0..3] of TPoint2f;
begin
  P := PathNew;
  SquarePts(0, 0, 100, Outer);
  SquarePts(40, 40, 20, Inner);
  P := PathPolygon(P, Outer);
  P := PathPolygon(P, Inner);
  Result := TJSONObject.Create;
  Result.Add('subpaths', Length(P.Subpaths));
  Result.Add('closed_both', P.Subpaths[0].Closed and P.Subpaths[1].Closed);
end;

function PathProbeRotated90: TJSONObject;
var
  P, R: TFlattenedPath;
  Unchanged: Boolean;
begin
  P := PathMoveTo(PathNew, 1, 0);
  R := PathRotated(P, Pi / 2, 0, 0);
  Result := TJSONObject.Create;
  Result.Add('x', Round(R.Subpaths[0].Points[0].X * 1.0E8) / 1.0E8);
  Result.Add('y', Trunc(R.Subpaths[0].Points[0].Y + 0.5));
  Unchanged := (Abs(R.Subpaths[0].Points[0].X - 1) < 1e-4) and
    (Abs(R.Subpaths[0].Points[0].Y) < 1e-4);
  Result.Add('unchanged', Unchanged);
end;

function PathProbeRotatedTiny: Boolean;
var
  P, R: TFlattenedPath;
  Sq: array[0..3] of TPoint2f;
begin
  SquarePts(0, 0, 10, Sq);
  P := PathPolygon(PathNew, Sq);
  R := PathRotated(P, 1e-7, 0, 0);
  Result := (Length(R.Subpaths) = Length(P.Subpaths)) and
    (Abs(R.Subpaths[0].Points[0].X - P.Subpaths[0].Points[0].X) < 1e-5);
end;

end.