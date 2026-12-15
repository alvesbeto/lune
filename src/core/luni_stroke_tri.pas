unit luni_stroke_tri;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math;

type
  TPt = record X, Y: Single; end;
  TPtArr = array of TPt;
  TTri = record I0, I1, I2: Integer; Aa: LongWord; end;
  TTriArr = array of TTri;

function TriangulatePoly(const Pts: TPtArr): TTriArr;
function MeshArea(const V: TPtArr; const T: TTriArr): Double;
function HitsAt(const V: TPtArr; const T: TTriArr; X, Y: Single): Integer;

type
  TContourList = array of TPtArr;

function TriangulateCompound(const Contours: TContourList; out Verts: TPtArr): TTriArr;

implementation

function PolygonSignedArea2(const Pts: TPtArr): Single;
var
  I, J, N: Integer;
begin
  Result := 0;
  N := Length(Pts);
  if N < 3 then Exit;
  for I := 0 to N - 1 do
  begin
    J := (I + 1) mod N;
    Result := Result + (Pts[I].X * Pts[J].Y - Pts[J].X * Pts[I].Y);
  end;
end;

function TriangulatePoly(const Pts: TPtArr): TTriArr;
var
  N, M, I, K, Ia, Ib, Ic, Misses, OutLen: Integer;
  Ccw, Convex, Empty: Boolean;
  Ring: array of Integer;

  function CrossTri(const A, B, C: TPt): Single; inline;
  var
    V: Single;
  begin
    V := (B.X - A.X) * (C.Y - A.Y) - (B.Y - A.Y) * (C.X - A.X);
    if Ccw then Result := V else Result := -V;
  end;

  procedure PushTri(A, B, C: Integer);
  begin
    SetLength(Result, OutLen + 1);
    Result[OutLen].I0 := A;
    Result[OutLen].I1 := B;
    Result[OutLen].I2 := C;
    Inc(OutLen);
  end;

  procedure RemoveRingAt(Pos: Integer);
  var
    R: Integer;
  begin
    for R := Pos to High(Ring) - 1 do Ring[R] := Ring[R + 1];
    SetLength(Ring, Length(Ring) - 1);
  end;

begin
  SetLength(Result, 0);
  N := Length(Pts);
  if N < 3 then Exit;
  Ccw := PolygonSignedArea2(Pts) > 0;
  SetLength(Ring, N);
  for I := 0 to N - 1 do Ring[I] := I;
  OutLen := 0;
  Misses := 0;
  I := 0;
  while Length(Ring) > 3 do
  begin
    M := Length(Ring);
    Ia := Ring[(I + M - 1) mod M];
    Ib := Ring[I mod M];
    Ic := Ring[(I + 1) mod M];
    Convex := CrossTri(Pts[Ia], Pts[Ib], Pts[Ic]) > 0;
    Empty := Convex;
    if Empty then
      for K := 0 to M - 1 do
        if (Ring[K] <> Ia) and (Ring[K] <> Ib) and (Ring[K] <> Ic) then
          if (CrossTri(Pts[Ia], Pts[Ib], Pts[Ring[K]]) >= 0) and
             (CrossTri(Pts[Ib], Pts[Ic], Pts[Ring[K]]) >= 0) and
             (CrossTri(Pts[Ic], Pts[Ia], Pts[Ring[K]]) >= 0) then
          begin Empty := False; Break; end;
    if Empty or ((Misses >= M) and (CrossTri(Pts[Ia], Pts[Ib], Pts[Ic]) = 0)) then
    begin
      if Empty then PushTri(Ia, Ib, Ic);
      RemoveRingAt(I mod M);
      Misses := 0;
      I := I mod Length(Ring);
    end
    else
    begin
      Inc(Misses);
      if Misses > 2 * M then
      begin
        for K := 1 to Length(Ring) - 2 do PushTri(Ring[0], Ring[K], Ring[K + 1]);
        Exit;
      end;
      I := (I + 1) mod M;
    end;
  end;
  if Length(Ring) = 3 then PushTri(Ring[0], Ring[1], Ring[2]);
end;

function OwnsTri(const P, U, V, W: TPt): Boolean; inline;
var
  Swap: Boolean;
  Lo, Hi, E: TPt;
  Side, Val: Single;
begin
  Swap := (U.X > V.X) or ((U.X = V.X) and (U.Y > V.Y));
  if Swap then begin Lo := V; Hi := U; end else begin Lo := U; Hi := V; end;
  E.X := Hi.X - Lo.X; E.Y := Hi.Y - Lo.Y;
  Side := E.X * (W.Y - Lo.Y) - E.Y * (W.X - Lo.X);
  Val := E.X * (P.Y - Lo.Y) - E.Y * (P.X - Lo.X);
  if Side > 0 then Result := Val >= 0 else Result := Val < 0;
end;

function PointInTri(const P, A, B, C: TPt): Boolean;
begin
  Result := OwnsTri(P, A, B, C) and OwnsTri(P, B, C, A) and OwnsTri(P, C, A, B);
end;

function HitsAt(const V: TPtArr; const T: TTriArr; X, Y: Single): Integer;
var
  I: Integer;
  P: TPt;
begin
  Result := 0;
  P.X := X; P.Y := Y;
  for I := 0 to High(T) do
    if PointInTri(P, V[T[I].I0], V[T[I].I1], V[T[I].I2]) then
      Inc(Result);
end;

function MeshArea(const V: TPtArr; const T: TTriArr): Double;
var
  I: Integer;
  Pa, Pb, Pc: TPt;
  Cross: Double;
begin
  Result := 0;
  for I := 0 to High(T) do
  begin
    Pa := V[T[I].I0];
    Pb := V[T[I].I1];
    Pc := V[T[I].I2];
    Cross := (Pb.X - Pa.X) * (Pc.Y - Pa.Y) - (Pb.Y - Pa.Y) * (Pc.X - Pa.X);
    Result := Result + Abs(Cross) * 0.5;
  end;
end;

function TriangulateCompound(const Contours: TContourList; out Verts: TPtArr): TTriArr;
var
  I, J, Base: Integer;
  Local: TTriArr;
begin
  SetLength(Verts, 0);
  SetLength(Result, 0);
  for I := 0 to High(Contours) do
  begin
    if Length(Contours[I]) < 3 then Continue;
    Local := TriangulatePoly(Contours[I]);
    Base := Length(Verts);
    SetLength(Verts, Base + Length(Contours[I]));
    for J := 0 to High(Contours[I]) do Verts[Base + J] := Contours[I][J];
    for J := 0 to High(Local) do
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)].I0 := Local[J].I0 + Base;
      Result[High(Result)].I1 := Local[J].I1 + Base;
      Result[High(Result)].I2 := Local[J].I2 + Base;
    end;
  end;
end;

end.