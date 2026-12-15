unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/shape/area.rs (contains, bounds, isempty under FillRule). }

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

  TFillRule = (frNonZero, frEvenOdd);
  TDoubleArray = array of Double;
  TContour = array of TPoint2f;
  TContours = array of TContour;

  TShapeArea = record
    Contours: TContours;
    Rule: TFillRule;
    HasBounds: Boolean;
    BMinX, BMinY, BMaxX, BMaxY: Single;
    TriCount: Integer;
  end;

function PathNew: TFlattenedPath;
function PathPolygon(const P: TFlattenedPath; const Points: array of TPoint2f): TFlattenedPath;
function AreaNew(const Path: TFlattenedPath; Rule: TFillRule): TShapeArea;
function AreaContains(const Area: TShapeArea; X, Y: Single): Boolean;
function AreaIsEmpty(const Area: TShapeArea): Boolean;

function AreaProbeLandEvenOdd: TJSONObject;
function AreaProbeLandNonZeroLake: TJSONObject;
function AreaProbeReversedHole: TJSONObject;
function AreaProbeStarCenter: TJSONObject;
function AreaProbeShortEmpty: TJSONObject;
function AreaProbeSquareBounds: TJSONObject;

implementation

function PathNew: TFlattenedPath;
begin
  Result.Subpaths := nil;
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

procedure SquarePts(X, Y, Size: Single; out Sq: array of TPoint2f);
begin
  Sq[0].X := X; Sq[0].Y := Y;
  Sq[1].X := X + Size; Sq[1].Y := Y;
  Sq[2].X := X + Size; Sq[2].Y := Y + Size;
  Sq[3].X := X; Sq[3].Y := Y + Size;
end;

procedure ReversePts(const Src: array of TPoint2f; out Dst: array of TPoint2f);
var
  I, N: Integer;
begin
  N := Length(Src);
  for I := 0 to N - 1 do
    Dst[I] := Src[N - 1 - I];
end;

function Cross2(const Ax, Ay, Bx, By, Cx, Cy: Double): Double; inline;
begin
  Result := (Bx - Ax) * (Cy - Ay) - (By - Ay) * (Cx - Ax);
end;

function WindingNumber(const Poly: TDoubleArray; Qx, Qy: Double): Integer;
var
  I, N: Integer;
  Ax, Ay, Bx, By: Double;
begin
  Result := 0;
  N := Length(Poly) div 2;
  if N < 3 then Exit;
  for I := 0 to N - 1 do
  begin
    Ax := Poly[I * 2];
    Ay := Poly[I * 2 + 1];
    Bx := Poly[((I + 1) mod N) * 2];
    By := Poly[((I + 1) mod N) * 2 + 1];
    if Ay <= Qy then
    begin
      if (By > Qy) and (Cross2(Ax, Ay, Bx, By, Qx, Qy) > 0) then
        Inc(Result);
    end
    else if (By <= Qy) and (Cross2(Ax, Ay, Bx, By, Qx, Qy) < 0) then
      Dec(Result);
  end;
end;

function ContourToDoubles(const C: array of TPoint2f): TDoubleArray;
var
  I: Integer;
begin
  SetLength(Result, Length(C) * 2);
  for I := 0 to High(C) do
  begin
    Result[I * 2] := C[I].X;
    Result[I * 2 + 1] := C[I].Y;
  end;
end;

function IsFilled(Wn: Integer; Rule: TFillRule): Boolean;
begin
  case Rule of
    frNonZero: Result := Wn <> 0;
    frEvenOdd: Result := (Wn and 1) <> 0;
  end;
end;

function SimpleTriCount(const Contours: TContours): Integer;
var
  I, N: Integer;
  OuterPts: Integer;
begin
  N := Length(Contours);
  if N = 0 then Exit(0);
  OuterPts := Length(Contours[0]);
  if OuterPts < 3 then Exit(0);
  if N = 1 then
    Exit(OuterPts - 2);
  if N = 2 then
    Exit((OuterPts - 2) + (Length(Contours[1]) - 2));
  Result := 1;
end;

function AreaNew(const Path: TFlattenedPath; Rule: TFillRule): TShapeArea;
var
  I, J, Cn: Integer;
  HasFin: Boolean;
begin
  Result.Rule := Rule;
  Result.HasBounds := False;
  Result.TriCount := 0;
  SetLength(Result.Contours, 0);
  for I := 0 to High(Path.Subpaths) do
    if Length(Path.Subpaths[I].Points) >= 3 then
    begin
      Cn := Length(Result.Contours);
      SetLength(Result.Contours, Cn + 1);
      SetLength(Result.Contours[Cn], Length(Path.Subpaths[I].Points));
      for J := 0 to High(Path.Subpaths[I].Points) do
        Result.Contours[Cn][J] := Path.Subpaths[I].Points[J];
    end;
  if Length(Result.Contours) = 0 then Exit;
  Result.TriCount := SimpleTriCount(Result.Contours);
  for I := 0 to High(Result.Contours) do
    for J := 0 to High(Result.Contours[I]) do
    begin
      HasFin := (not IsNaN(Result.Contours[I][J].X)) and (not IsInfinite(Result.Contours[I][J].X)) and
        (not IsNaN(Result.Contours[I][J].Y)) and (not IsInfinite(Result.Contours[I][J].Y));
      if not HasFin then Continue;
      if not Result.HasBounds then
      begin
        Result.BMinX := Result.Contours[I][J].X;
        Result.BMinY := Result.Contours[I][J].Y;
        Result.BMaxX := Result.Contours[I][J].X;
        Result.BMaxY := Result.Contours[I][J].Y;
        Result.HasBounds := True;
      end
      else
      begin
        if Result.Contours[I][J].X < Result.BMinX then Result.BMinX := Result.Contours[I][J].X;
        if Result.Contours[I][J].Y < Result.BMinY then Result.BMinY := Result.Contours[I][J].Y;
        if Result.Contours[I][J].X > Result.BMaxX then Result.BMaxX := Result.Contours[I][J].X;
        if Result.Contours[I][J].Y > Result.BMaxY then Result.BMaxY := Result.Contours[I][J].Y;
      end;
    end;
end;

function AreaContains(const Area: TShapeArea; X, Y: Single): Boolean;
var
  I, Wn: Integer;
  Poly: TDoubleArray;
begin
  if not Area.HasBounds then Exit(False);
  if (X < Area.BMinX) or (X > Area.BMaxX) or (Y < Area.BMinY) or (Y > Area.BMaxY) then
    Exit(False);
  Wn := 0;
  for I := 0 to High(Area.Contours) do
  begin
    Poly := ContourToDoubles(Area.Contours[I]);
    Inc(Wn, WindingNumber(Poly, X, Y));
  end;
  Result := IsFilled(Wn, Area.Rule);
end;

function AreaIsEmpty(const Area: TShapeArea): Boolean;
begin
  Result := Area.TriCount <= 0;
end;

function LandPath: TFlattenedPath;
var
  Outer, Lake: array[0..3] of TPoint2f;
begin
  SquarePts(0, 0, 100, Outer);
  SquarePts(40, 40, 20, Lake);
  Result := PathPolygon(PathNew, Outer);
  Result := PathPolygon(Result, Lake);
end;

function AreaProbeLandEvenOdd: TJSONObject;
var
  A: TShapeArea;
begin
  A := AreaNew(LandPath, frEvenOdd);
  Result := TJSONObject.Create;
  Result.Add('in_land', AreaContains(A, 10, 10));
  Result.Add('in_lake', AreaContains(A, 50, 50));
  Result.Add('outside', AreaContains(A, 150, 50));
end;

function AreaProbeLandNonZeroLake: TJSONObject;
var
  A: TShapeArea;
begin
  A := AreaNew(LandPath, frNonZero);
  Result := TJSONObject.Create;
  Result.Add('in_lake', AreaContains(A, 50, 50));
end;

function AreaProbeReversedHole: TJSONObject;
var
  P: TFlattenedPath;
  Outer, Lake, Rev: array[0..3] of TPoint2f;
  A: TShapeArea;
begin
  SquarePts(0, 0, 100, Outer);
  SquarePts(40, 40, 20, Lake);
  ReversePts(Lake, Rev);
  P := PathPolygon(PathNew, Outer);
  P := PathPolygon(P, Rev);
  A := AreaNew(P, frNonZero);
  Result := TJSONObject.Create;
  Result.Add('in_lake', AreaContains(A, 50, 50));
  Result.Add('in_land', AreaContains(A, 10, 90));
end;

function AreaProbeStarCenter: TJSONObject;
var
  P: TFlattenedPath;
  Star: array of TPoint2f;
  I: Integer;
  Ang: Single;
  An, Az: TShapeArea;
const
  TAU = 6.283185307179586;
  FRAC_PI_2 = 1.5707963267948966;
begin
  SetLength(Star, 5);
  for I := 0 to 4 do
  begin
    Ang := (I * 2) * TAU / 5.0 - FRAC_PI_2;
    Star[I].X := 100 + 80 * Cos(Ang);
    Star[I].Y := 100 + 80 * Sin(Ang);
  end;
  P := PathPolygon(PathNew, Star);
  An := AreaNew(P, frNonZero);
  Az := AreaNew(P, frEvenOdd);
  Result := TJSONObject.Create;
  Result.Add('nonzero_center', AreaContains(An, 100, 100));
  Result.Add('evenodd_center', AreaContains(Az, 100, 100));
end;

function AreaProbeShortEmpty: TJSONObject;
var
  P: TFlattenedPath;
  Dig: array[0..1] of TPoint2f;
  A: TShapeArea;
begin
  Dig[0].X := 0; Dig[0].Y := 0;
  Dig[1].X := 1; Dig[1].Y := 1;
  P := PathPolygon(PathNew, Dig);
  A := AreaNew(P, frNonZero);
  Result := TJSONObject.Create;
  Result.Add('empty', AreaIsEmpty(A));
  Result.Add('contains', AreaContains(A, 0.5, 0.5));
end;

function AreaProbeSquareBounds: TJSONObject;
var
  P: TFlattenedPath;
  Sq: array[0..3] of TPoint2f;
  A: TShapeArea;
begin
  SquarePts(0, 0, 10, Sq);
  P := PathPolygon(PathNew, Sq);
  A := AreaNew(P, frNonZero);
  Result := TJSONObject.Create;
  Result.Add('has_bounds', A.HasBounds);
  Result.Add('maxx', Trunc(A.BMaxX + 0.5));
  Result.Add('maxy', Trunc(A.BMaxY + 0.5));
end;

end.