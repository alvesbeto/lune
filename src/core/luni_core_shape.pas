unit luni_core_shape;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/shape.rs, svg_path.rs, and triangulate.rs for Luni.
  Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Math;

type
  TShapeColor = record
    R, G, B, A: Single;
  end;

  TPoint2f = record
    X, Y: Single;
  end;
  TPoint2fArray = array of TPoint2f;

  TTriangleIdx = record
    I0, I1, I2: Integer;
    AaMask: LongWord; { bit 0: I0->I1, bit 1: I1->I2, bit 2: I2->I0 }
  end;
  TTriangleArray = array of TTriangleIdx;

  TLineCap = (lcButt, lcRound, lcSquare);
  TFillRule = (frNonZero, frEvenOdd);

  TSubpath = record
    Points: TPoint2fArray;
    Closed: Boolean;
  end;

  TSvgPath = record
    Subpaths: array of TSubpath;
  end;

  TShapeOpKind = (sokStroke, sokFill, sokRect);

  TShapeOp = record
    Kind: TShapeOpKind;
    Points: TPoint2fArray;
    Holes: array of TPoint2fArray;
    Closed: Boolean;
    Width: Single;
    Cap: TLineCap;
    Color: TShapeColor;
    RectX, RectY, RectW, RectH, RectRadius: Single;
  end;

  TShape = record
    Ops: array of TShapeOp;
    HasViewBox: Boolean;
    ViewBoxW, ViewBoxH: Single;
  end;

  TShapeArea = record
    Contours: array of TPoint2fArray;
    Rule: TFillRule;
    HasBounds: Boolean;
    BMinX, BMinY, BMaxX, BMaxY: Single;
    Verts: TPoint2fArray;
    Tris: TTriangleArray;
  end;

function Pt2(X, Y: Single): TPoint2f;
function TriangulatePolygon(const Points: array of TPoint2f): TTriangleArray;
function TriangulatePolygonWithHoles(const Outer: array of TPoint2f;
  const Holes: array of TPoint2fArray; out CombinedVerts: TPoint2fArray): TTriangleArray;
function PolygonSignedArea2(const Points: array of TPoint2f): Single;

function SvgPathNew: TSvgPath;
procedure SvgPathMoveTo(var P: TSvgPath; X, Y: Single);
procedure SvgPathLineTo(var P: TSvgPath; X, Y: Single);
procedure SvgPathQuadTo(var P: TSvgPath; CX, CY, X, Y: Single);
procedure SvgPathCubicTo(var P: TSvgPath; C1X, C1Y, C2X, C2Y, X, Y: Single);
procedure SvgPathArcTo(var P: TSvgPath; FromX, FromY, Rx, Ry, AngleDeg: Single;
  LargeArc, Sweep: Boolean; ToX, ToY: Single);
procedure SvgPathClose(var P: TSvgPath);
function ParseSvgPath(const D: string; out Path: TSvgPath): Boolean;
function PathFromSvg(const D: string; out Path: TSvgPath): Boolean;
function PathPolygon(const Path: TSvgPath; const Points: array of TPoint2f): TSvgPath;
function PathRotated(const Path: TSvgPath; Radians: Single; PivotX, PivotY: Single): TSvgPath;

function ShapeAreaNew(const Path: TSvgPath; Rule: TFillRule): TShapeArea;
function ShapeAreaContains(const Area: TShapeArea; X, Y: Single): Boolean;
function ShapeAreaIsEmpty(const Area: TShapeArea): Boolean;

function ShapeCol(R, G, B, A: Single): TShapeColor;
function ShapeNew: TShape;
procedure ShapeSetViewBox(var S: TShape; W, H: Single);
procedure ShapeAddStroke(var S: TShape; const Points: array of TPoint2f;
  Closed: Boolean; Width: Single; Cap: TLineCap; const C: TShapeColor);
procedure ShapeAddLine(var S: TShape; AX, AY, BX, BY, Width: Single;
  Cap: TLineCap; const C: TShapeColor);
procedure ShapeAddFill(var S: TShape; const Points: array of TPoint2f; const C: TShapeColor);
procedure ShapeAddFillWithHoles(var S: TShape; const Outer: array of TPoint2f;
  const Holes: array of TPoint2fArray; const C: TShapeColor);
procedure ShapeAddRect(var S: TShape; X, Y, W, H, Radius: Single; const C: TShapeColor);
procedure ShapeAddStrokePath(var S: TShape; const P: TSvgPath; Width: Single;
  Cap: TLineCap; const C: TShapeColor);
procedure ShapeAddFillPath(var S: TShape; const P: TSvgPath; const C: TShapeColor);
function ShapeAddStrokeSvg(var S: TShape; const D: string; Width: Single;
  Cap: TLineCap; const C: TShapeColor): Boolean;
function ShapeAddFillSvg(var S: TShape; const D: string; const C: TShapeColor): Boolean;

implementation

function ShapeCol(R, G, B, A: Single): TShapeColor;
begin
  Result.R := R; Result.G := G; Result.B := B; Result.A := A;
end;

function Pt2(X, Y: Single): TPoint2f;
begin
  Result.X := X;
  Result.Y := Y;
end;

function PolygonSignedArea2(const Points: array of TPoint2f): Single;
var
  I, J, N: Integer;
begin
  Result := 0.0;
  N := Length(Points);
  if N < 3 then Exit;
  for I := 0 to N - 1 do
  begin
    J := (I + 1) mod N;
    Result := Result + (Points[I].X * Points[J].Y - Points[J].X * Points[I].Y);
  end;
end;

function TriangulatePolygon(const Points: array of TPoint2f): TTriangleArray;
var
  N, M, I, K, Ia, Ib, Ic, Misses, OutLen: Integer;
  Area: Single;
  Ccw, Convex, Empty, IsBoundary: Boolean;
  Ring: array of Integer;

  function CrossTri(A, B, C: TPoint2f): Single; inline;
  var
    V: Single;
  begin
    V := (B.X - A.X) * (C.Y - A.Y) - (B.Y - A.Y) * (C.X - A.X);
    if Ccw then Result := V else Result := -V;
  end;

  function IsBoundEdge(U, V: Integer): LongWord; inline;
  begin
    if ((U + 1) mod N = V) or ((V + 1) mod N = U) then Result := 1
    else Result := 0;
  end;

  function EdgeMask(A, B, C: Integer): LongWord; inline;
  begin
    Result := IsBoundEdge(A, B) or (IsBoundEdge(B, C) shl 1) or (IsBoundEdge(C, A) shl 2);
  end;

  procedure PushTri(A, B, C: Integer);
  begin
    SetLength(Result, OutLen + 1);
    Result[OutLen].I0 := A;
    Result[OutLen].I1 := B;
    Result[OutLen].I2 := C;
    Result[OutLen].AaMask := EdgeMask(A, B, C);
    Inc(OutLen);
  end;

  procedure RemoveRingAt(Pos: Integer);
  var
    R: Integer;
  begin
    for R := Pos to High(Ring) - 1 do
      Ring[R] := Ring[R + 1];
    SetLength(Ring, Length(Ring) - 1);
  end;

begin
  SetLength(Result, 0);
  N := Length(Points);
  if N < 3 then Exit;

  Area := PolygonSignedArea2(Points);
  Ccw := Area > 0.0;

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
    Convex := CrossTri(Points[Ia], Points[Ib], Points[Ic]) > 0.0;
    Empty := Convex;
    if Empty then
    begin
      for K := 0 to M - 1 do
      begin
        if (Ring[K] = Ia) or (Ring[K] = Ib) or (Ring[K] = Ic) then Continue;
        if ((Abs(Points[Ring[K]].X - Points[Ia].X) < 1e-5) and (Abs(Points[Ring[K]].Y - Points[Ia].Y) < 1e-5)) or
           ((Abs(Points[Ring[K]].X - Points[Ib].X) < 1e-5) and (Abs(Points[Ring[K]].Y - Points[Ib].Y) < 1e-5)) or
           ((Abs(Points[Ring[K]].X - Points[Ic].X) < 1e-5) and (Abs(Points[Ring[K]].Y - Points[Ic].Y) < 1e-5)) then
          Continue;
        if (CrossTri(Points[Ia], Points[Ib], Points[Ring[K]]) >= 0.0) and
           (CrossTri(Points[Ib], Points[Ic], Points[Ring[K]]) >= 0.0) and
           (CrossTri(Points[Ic], Points[Ia], Points[Ring[K]]) >= 0.0) then
        begin
          Empty := False;
          Break;
        end;
      end;
    end;

    if Empty or ((Misses >= M) and (CrossTri(Points[Ia], Points[Ib], Points[Ic]) = 0.0)) then
    begin
      if Empty then
        PushTri(Ia, Ib, Ic);
      RemoveRingAt(I mod M);
      Misses := 0;
      I := I mod Length(Ring);
    end
    else
    begin
      Inc(Misses);
      if Misses > 2 * M then
      begin
        for K := 1 to Length(Ring) - 2 do
          PushTri(Ring[0], Ring[K], Ring[K + 1]);
        Exit;
      end;
      I := (I + 1) mod M;
    end;
  end;

  IsBoundary := Length(Ring) = 3;
  if IsBoundary then
    PushTri(Ring[0], Ring[1], Ring[2]);
end;

function TriangulatePolygonWithHoles(const Outer: array of TPoint2f;
  const Holes: array of TPoint2fArray; out CombinedVerts: TPoint2fArray): TTriangleArray;
type
  THoleMeta = record
    VertIndices: array of Integer;
    MaxX, MinY: Single;
    RightmostPos: Integer;
  end;
var
  I, J, K, HIdx, OuterLen, HoleLen, TotalVerts, BestRIdx, MVert: Integer;
  Ring, Splice: array of Integer;
  HolesMeta: array of THoleMeta;
  TmpMeta: THoleMeta;
  MA, A, B, HitPt, P, Q, Prev, Next: TPoint2f;
  BestX, TParam, XHit, BestTan, TanV, DX, DY, D2, BestD2: Single;
  BestEdgeA, BestEdgeB, PIdx, Chosen: Integer;
  HasEdge, HasReflex: Boolean;
  Area: Single;

  function Cross2D(const P0, P1, P2: TPoint2f): Single; inline;
  begin
    Result := (P1.X - P0.X) * (P2.Y - P0.Y) - (P1.Y - P0.Y) * (P2.X - P0.X);
  end;

  function InConeSimple(const PrevP, CurrP, NextP, TargetP: TPoint2f): Boolean; inline;
  begin
    if Cross2D(PrevP, CurrP, NextP) >= 0.0 then
      Result := (Cross2D(CurrP, TargetP, PrevP) > 0.0) and (Cross2D(TargetP, CurrP, NextP) > 0.0)
    else
      Result := not ((Cross2D(CurrP, TargetP, NextP) >= 0.0) and (Cross2D(TargetP, CurrP, PrevP) >= 0.0));
  end;

  function PtInTriSimple(const P0, A0, B0, C0: TPoint2f): Boolean; inline;
  var
    S1, S2, S3: Single;
  begin
    S1 := Cross2D(A0, B0, P0);
    S2 := Cross2D(B0, C0, P0);
    S3 := Cross2D(C0, A0, P0);
    Result := ((S1 >= -1e-4) and (S2 >= -1e-4) and (S3 >= -1e-4)) or
              ((S1 <= 1e-4) and (S2 <= 1e-4) and (S3 <= 1e-4));
  end;

  procedure SpliceIntoRing(InsertAfterIdx: Integer; const NewIds: array of Integer);
  var
    OldLen, AddLen, W: Integer;
  begin
    OldLen := Length(Ring);
    AddLen := Length(NewIds);
    SetLength(Ring, OldLen + AddLen);
    for W := OldLen - 1 downto InsertAfterIdx + 1 do
      Ring[W + AddLen] := Ring[W];
    for W := 0 to AddLen - 1 do
      Ring[InsertAfterIdx + 1 + W] := NewIds[W];
  end;

var
  StitchedPts: TPoint2fArray;
  StitchedTris: TTriangleArray;
begin
  SetLength(Result, 0);
  SetLength(CombinedVerts, 0);
  OuterLen := Length(Outer);
  if OuterLen < 3 then Exit;

  if Length(Holes) = 0 then
  begin
    SetLength(CombinedVerts, OuterLen);
    for I := 0 to OuterLen - 1 do CombinedVerts[I] := Outer[I];
    Exit(TriangulatePolygon(CombinedVerts));
  end;

  { Enforce CCW outer orientation }
  TotalVerts := OuterLen;
  for I := 0 to High(Holes) do
    if Length(Holes[I]) >= 3 then Inc(TotalVerts, Length(Holes[I]));
  SetLength(CombinedVerts, TotalVerts);

  Area := PolygonSignedArea2(Outer);
  for I := 0 to OuterLen - 1 do
    if Area >= 0.0 then CombinedVerts[I] := Outer[I]
    else CombinedVerts[I] := Outer[OuterLen - 1 - I];

  SetLength(Ring, OuterLen);
  for I := 0 to OuterLen - 1 do Ring[I] := I;

  { Collect holes sorted rightmost first, normalized CW (negative signed area) }
  SetLength(HolesMeta, 0);
  J := OuterLen;
  for I := 0 to High(Holes) do
  begin
    HoleLen := Length(Holes[I]);
    if HoleLen < 3 then Continue;
    HIdx := Length(HolesMeta);
    SetLength(HolesMeta, HIdx + 1);
    SetLength(HolesMeta[HIdx].VertIndices, HoleLen);
    Area := PolygonSignedArea2(Holes[I]);
    for K := 0 to HoleLen - 1 do
    begin
      if Area <= 0.0 then CombinedVerts[J + K] := Holes[I][K]
      else CombinedVerts[J + K] := Holes[I][HoleLen - 1 - K];
      HolesMeta[HIdx].VertIndices[K] := J + K;
    end;
    HolesMeta[HIdx].RightmostPos := 0;
    HolesMeta[HIdx].MaxX := CombinedVerts[HolesMeta[HIdx].VertIndices[0]].X;
    HolesMeta[HIdx].MinY := CombinedVerts[HolesMeta[HIdx].VertIndices[0]].Y;
    for K := 1 to HoleLen - 1 do
    begin
      P := CombinedVerts[HolesMeta[HIdx].VertIndices[K]];
      if (P.X > HolesMeta[HIdx].MaxX) or ((P.X = HolesMeta[HIdx].MaxX) and (P.Y < HolesMeta[HIdx].MinY)) then
      begin
        HolesMeta[HIdx].RightmostPos := K;
        HolesMeta[HIdx].MaxX := P.X;
        HolesMeta[HIdx].MinY := P.Y;
      end;
    end;
    Inc(J, HoleLen);
  end;

  { Sort descending by MaxX, ascending by MinY }
  for I := 1 to High(HolesMeta) do
  begin
    TmpMeta := HolesMeta[I];
    K := I - 1;
    while (K >= 0) and ((HolesMeta[K].MaxX < TmpMeta.MaxX) or
          ((HolesMeta[K].MaxX = TmpMeta.MaxX) and (HolesMeta[K].MinY > TmpMeta.MinY))) do
    begin
      HolesMeta[K + 1] := HolesMeta[K];
      Dec(K);
    end;
    HolesMeta[K + 1] := TmpMeta;
  end;

  { David Eberly mutually-visible bridge stitching }
  for HIdx := 0 to High(HolesMeta) do
  begin
    MVert := HolesMeta[HIdx].VertIndices[HolesMeta[HIdx].RightmostPos];
    MA := CombinedVerts[MVert];
    BestX := 1e30;
    HasEdge := False;
    BestEdgeA := 0; BestEdgeB := 0;
    for I := 0 to High(Ring) do
    begin
      J := (I + 1) mod Length(Ring);
      A := CombinedVerts[Ring[I]];
      B := CombinedVerts[Ring[J]];
      if (A.Y <= MA.Y) and (B.Y >= MA.Y) and (A.Y < B.Y) then
      begin
        TParam := (MA.Y - A.Y) / (B.Y - A.Y);
        XHit := A.X + TParam * (B.X - A.X);
        if (XHit >= MA.X - 1e-4) and (XHit < BestX - 1e-4) then
        begin
          BestX := XHit;
          BestEdgeA := I;
          BestEdgeB := J;
          HasEdge := True;
        end;
      end;
    end;

    if not HasEdge then
      BestRIdx := 0
    else
    begin
      HitPt := Pt2(BestX, MA.Y);
      A := CombinedVerts[Ring[BestEdgeA]];
      B := CombinedVerts[Ring[BestEdgeB]];
      if A.X >= B.X then PIdx := BestEdgeA else PIdx := BestEdgeB;
      P := CombinedVerts[Ring[PIdx]];

      HasReflex := False;
      BestTan := 1e30; BestD2 := 1e30; Chosen := PIdx;
      for K := 0 to High(Ring) do
      begin
        Q := CombinedVerts[Ring[K]];
        if Ring[K] = Ring[PIdx] then Continue;
        Prev := CombinedVerts[Ring[(K + Length(Ring) - 1) mod Length(Ring)]];
        Next := CombinedVerts[Ring[(K + 1) mod Length(Ring)]];
        if Cross2D(Prev, Q, Next) > 1e-4 then Continue;
        if not PtInTriSimple(Q, MA, HitPt, P) then Continue;
        if not InConeSimple(Prev, Q, Next, MA) then Continue;
        DX := Max(0.0, Q.X - MA.X);
        DY := Abs(Q.Y - MA.Y);
        if DX > 1e-6 then TanV := DY / DX else TanV := 1e30;
        D2 := (Q.X - MA.X) * (Q.X - MA.X) + (Q.Y - MA.Y) * (Q.Y - MA.Y);
        if (not HasReflex) or (TanV < BestTan - 1e-6) or ((Abs(TanV - BestTan) <= 1e-6) and (D2 < BestD2)) then
        begin
          HasReflex := True;
          BestTan := TanV;
          BestD2 := D2;
          Chosen := K;
        end;
      end;
      BestRIdx := Chosen;
    end;

    HoleLen := Length(HolesMeta[HIdx].VertIndices);
    SetLength(Splice, HoleLen + 2);
    for K := 0 to HoleLen do
      Splice[K] := HolesMeta[HIdx].VertIndices[(HolesMeta[HIdx].RightmostPos + K) mod HoleLen];
    Splice[HoleLen + 1] := Ring[BestRIdx];
    SpliceIntoRing(BestRIdx, Splice);
  end;

  SetLength(StitchedPts, Length(Ring));
  for I := 0 to High(Ring) do
    StitchedPts[I] := CombinedVerts[Ring[I]];
  StitchedTris := TriangulatePolygon(StitchedPts);
  SetLength(Result, Length(StitchedTris));
  for I := 0 to High(StitchedTris) do
  begin
    Result[I].I0 := Ring[StitchedTris[I].I0];
    Result[I].I1 := Ring[StitchedTris[I].I1];
    Result[I].I2 := Ring[StitchedTris[I].I2];
    Result[I].AaMask := StitchedTris[I].AaMask;
  end;
end;

function SvgPathNew: TSvgPath;
begin
  SetLength(Result.Subpaths, 0);
end;

procedure AppendPointToCurrentSubpath(var P: TSvgPath; X, Y: Single);
var
  SLen, PLen: Integer;
begin
  SLen := Length(P.Subpaths);
  if SLen = 0 then
  begin
    SetLength(P.Subpaths, 1);
    P.Subpaths[0].Closed := False;
    SetLength(P.Subpaths[0].Points, 0);
    SLen := 1;
  end;
  PLen := Length(P.Subpaths[SLen - 1].Points);
  if (PLen > 0) and
     (Abs(P.Subpaths[SLen - 1].Points[PLen - 1].X - X) < 1e-6) and
     (Abs(P.Subpaths[SLen - 1].Points[PLen - 1].Y - Y) < 1e-6) then
    Exit;
  SetLength(P.Subpaths[SLen - 1].Points, PLen + 1);
  P.Subpaths[SLen - 1].Points[PLen] := Pt2(X, Y);
end;

function CurrentPoint(const P: TSvgPath): TPoint2f;
var
  SLen, PLen: Integer;
begin
  SLen := Length(P.Subpaths);
  if SLen = 0 then Exit(Pt2(0.0, 0.0));
  PLen := Length(P.Subpaths[SLen - 1].Points);
  if PLen = 0 then Exit(Pt2(0.0, 0.0));
  Result := P.Subpaths[SLen - 1].Points[PLen - 1];
end;

procedure SvgPathMoveTo(var P: TSvgPath; X, Y: Single);
var
  N: Integer;
begin
  N := Length(P.Subpaths);
  SetLength(P.Subpaths, N + 1);
  P.Subpaths[N].Closed := False;
  SetLength(P.Subpaths[N].Points, 1);
  P.Subpaths[N].Points[0] := Pt2(X, Y);
end;

procedure SvgPathLineTo(var P: TSvgPath; X, Y: Single);
begin
  AppendPointToCurrentSubpath(P, X, Y);
end;

procedure FlattenQuadRec(var P: TSvgPath; X0, Y0, CX, CY, X1, Y1: Single; Depth: Integer);
var
  MX, MY, Err, Tol: Single;
  M01X, M01Y, M12X, M12Y, MMX, MMY: Single;
begin
  Tol := 0.25;
  MX := (X0 + X1) * 0.5;
  MY := (Y0 + Y1) * 0.5;
  Err := Hypot(CX - MX, CY - MY);
  if (Err <= Tol) or (Depth >= 6) then
  begin
    AppendPointToCurrentSubpath(P, X1, Y1);
    Exit;
  end;
  M01X := (X0 + CX) * 0.5; M01Y := (Y0 + CY) * 0.5;
  M12X := (CX + X1) * 0.5; M12Y := (CY + Y1) * 0.5;
  MMX := (M01X + M12X) * 0.5; MMY := (M01Y + M12Y) * 0.5;
  FlattenQuadRec(P, X0, Y0, M01X, M01Y, MMX, MMY, Depth + 1);
  FlattenQuadRec(P, MMX, MMY, M12X, M12Y, X1, Y1, Depth + 1);
end;

procedure SvgPathQuadTo(var P: TSvgPath; CX, CY, X, Y: Single);
var
  Cur: TPoint2f;
begin
  Cur := CurrentPoint(P);
  FlattenQuadRec(P, Cur.X, Cur.Y, CX, CY, X, Y, 0);
end;

procedure FlattenCubicRec(var P: TSvgPath; X0, Y0, C1X, C1Y, C2X, C2Y, X1, Y1: Single; Depth: Integer);
var
  D1, D2, Err: Single;
  Q01X, Q01Y, Q12X, Q12Y, Q23X, Q23Y: Single;
  R01X, R01Y, R12X, R12Y, SX, SY: Single;
begin
  D1 := Abs((C1X - X0) * (Y1 - Y0) - (C1Y - Y0) * (X1 - X0));
  D2 := Abs((C2X - X0) * (Y1 - Y0) - (C2Y - Y0) * (X1 - X0));
  Err := Max(D1, D2) / Max(1.0, Hypot(X1 - X0, Y1 - Y0));
  if (Err <= 0.25) or (Depth >= 7) then
  begin
    AppendPointToCurrentSubpath(P, X1, Y1);
    Exit;
  end;
  Q01X := (X0 + C1X) * 0.5;  Q01Y := (Y0 + C1Y) * 0.5;
  Q12X := (C1X + C2X) * 0.5; Q12Y := (C1Y + C2Y) * 0.5;
  Q23X := (C2X + X1) * 0.5;  Q23Y := (C2Y + Y1) * 0.5;
  R01X := (Q01X + Q12X) * 0.5; R01Y := (Q01Y + Q12Y) * 0.5;
  R12X := (Q12X + Q23X) * 0.5; R12Y := (Q12Y + Q23Y) * 0.5;
  SX := (R01X + R12X) * 0.5; SY := (R01Y + R12Y) * 0.5;
  FlattenCubicRec(P, X0, Y0, Q01X, Q01Y, R01X, R01Y, SX, SY, Depth + 1);
  FlattenCubicRec(P, SX, SY, R12X, R12Y, Q23X, Q23Y, X1, Y1, Depth + 1);
end;

procedure SvgPathCubicTo(var P: TSvgPath; C1X, C1Y, C2X, C2Y, X, Y: Single);
var
  Cur: TPoint2f;
begin
  Cur := CurrentPoint(P);
  FlattenCubicRec(P, Cur.X, Cur.Y, C1X, C1Y, C2X, C2Y, X, Y, 0);
end;

procedure SvgPathArcTo(var P: TSvgPath; FromX, FromY, Rx, Ry, AngleDeg: Single;
  LargeArc, Sweep: Boolean; ToX, ToY: Single);
var
  ARx, ARy, Phi, SinPhi, CosPhi, Dx2, Dy2, X1p, Y1p: Double;
  Rx2, Ry2, X1p2, Y1p2, Lambda, SScale, Denom, Prod, Coef: Double;
  Cxp, Cyp, MidX, MidY, Cx, Cy, Ux, Uy, Vx, Vy, Theta1, DTheta: Double;
  Segs, I: Integer;
  Delta, Alpha, T0, T1, S0, C0, S1, C1: Double;
  Cp1, Cp2, EndPt: TPoint2f;

  function MapPt(X, Y: Double): TPoint2f;
  begin
    Result.X := Cx + CosPhi * ARx * X - SinPhi * ARy * Y;
    Result.Y := Cy + SinPhi * ARx * X + CosPhi * ARy * Y;
  end;

begin
  ARx := Abs(Double(Rx));
  ARy := Abs(Double(Ry));
  if (ARx = 0.0) or (ARy = 0.0) then
  begin
    SvgPathLineTo(P, ToX, ToY);
    Exit;
  end;
  Phi := Double(AngleDeg) * (Pi / 180.0);
  SinPhi := Sin(Phi);
  CosPhi := Cos(Phi);
  Dx2 := (Double(FromX) - Double(ToX)) * 0.5;
  Dy2 := (Double(FromY) - Double(ToY)) * 0.5;
  X1p := CosPhi * Dx2 + SinPhi * Dy2;
  Y1p := -SinPhi * Dx2 + CosPhi * Dy2;
  Rx2 := ARx * ARx;
  Ry2 := ARy * ARy;
  X1p2 := X1p * X1p;
  Y1p2 := Y1p * Y1p;
  Lambda := X1p2 / Rx2 + Y1p2 / Ry2;
  if Lambda > 1.0 then
  begin
    SScale := Sqrt(Lambda);
    ARx := ARx * SScale;
    ARy := ARy * SScale;
    Rx2 := ARx * ARx;
    Ry2 := ARy * ARy;
  end;
  Denom := Rx2 * Y1p2 + Ry2 * X1p2;
  Prod := Rx2 * Ry2;
  if Denom <= 0.0 then
  begin
    SvgPathLineTo(P, ToX, ToY);
    Exit;
  end;
  Coef := Sqrt(Max(0.0, (Prod - Denom) / Denom));
  if LargeArc = Sweep then Coef := -Coef;
  Cxp := Coef * (ARx * Y1p / ARy);
  Cyp := Coef * -(ARy * X1p / ARx);
  MidX := (Double(FromX) + Double(ToX)) * 0.5;
  MidY := (Double(FromY) + Double(ToY)) * 0.5;
  Cx := CosPhi * Cxp - SinPhi * Cyp + MidX;
  Cy := SinPhi * Cxp + CosPhi * Cyp + MidY;

  Ux := (X1p - Cxp) / ARx;
  Uy := (Y1p - Cyp) / ARy;
  Vx := (-X1p - Cxp) / ARx;
  Vy := (-Y1p - Cyp) / ARy;
  Theta1 := ArcTan2(Uy, Ux);
  DTheta := ArcTan2(Ux * Vy - Uy * Vx, Ux * Vx + Uy * Vy);
  if (not Sweep) and (DTheta > 0.0) then DTheta := DTheta - 2.0 * Pi
  else if Sweep and (DTheta < 0.0) then DTheta := DTheta + 2.0 * Pi;
  if Abs(DTheta) < 1e-9 then
  begin
    SvgPathLineTo(P, ToX, ToY);
    Exit;
  end;

  Segs := Max(1, Ceil(Abs(DTheta) / (Pi * 0.5)));
  Delta := DTheta / Segs;
  Alpha := (4.0 / 3.0) * Tan(Delta * 0.25);
  for I := 0 to Segs - 1 do
  begin
    T0 := Theta1 + I * Delta;
    T1 := T0 + Delta;
    S0 := Sin(T0); C0 := Cos(T0);
    S1 := Sin(T1); C1 := Cos(T1);
    Cp1 := MapPt(C0 - Alpha * S0, S0 + Alpha * C0);
    Cp2 := MapPt(C1 + Alpha * S1, S1 - Alpha * C1);
    if I + 1 = Segs then EndPt := Pt2(ToX, ToY)
    else EndPt := MapPt(C1, S1);
    SvgPathCubicTo(P, Cp1.X, Cp1.Y, Cp2.X, Cp2.Y, EndPt.X, EndPt.Y);
  end;
end;

procedure SvgPathClose(var P: TSvgPath);
var
  SLen: Integer;
begin
  SLen := Length(P.Subpaths);
  if SLen > 0 then
    P.Subpaths[SLen - 1].Closed := True;
end;

function PathFromSvg(const D: string; out Path: TSvgPath): Boolean;
begin
  Result := ParseSvgPath(D, Path);
end;

function PathPolygon(const Path: TSvgPath; const Points: array of TPoint2f): TSvgPath;
var
  N, I: Integer;
begin
  Result := Path;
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

function PathRotatePoint(Px, Py, PivotX, PivotY, SinA, CosA: Single): TPoint2f; inline;
var
  Dx, Dy: Single;
begin
  Dx := Px - PivotX;
  Dy := Py - PivotY;
  Result.X := PivotX + CosA * Dx - SinA * Dy;
  Result.Y := PivotY + SinA * Dx + CosA * Dy;
end;

function PathRotated(const Path: TSvgPath; Radians: Single; PivotX, PivotY: Single): TSvgPath;
var
  I, J: Integer;
  SinA, CosA: Single;
begin
  Result := Path;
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

function PlanarCross2(const Ax, Ay, Bx, By, Cx, Cy: Double): Double; inline;
begin
  Result := (Bx - Ax) * (Cy - Ay) - (By - Ay) * (Cx - Ax);
end;

function ShapeWindingNumber(const Points: array of TPoint2f; Qx, Qy: Double): Integer;
var
  I, N: Integer;
  Ax, Ay, Bx, By: Double;
begin
  Result := 0;
  N := Length(Points);
  if N < 3 then Exit;
  for I := 0 to N - 1 do
  begin
    Ax := Points[I].X;
    Ay := Points[I].Y;
    Bx := Points[(I + 1) mod N].X;
    By := Points[(I + 1) mod N].Y;
    if Ay <= Qy then
    begin
      if (By > Qy) and (PlanarCross2(Ax, Ay, Bx, By, Qx, Qy) > 0) then
        Inc(Result);
    end
    else if (By <= Qy) and (PlanarCross2(Ax, Ay, Bx, By, Qx, Qy) < 0) then
      Dec(Result);
  end;
end;

function ShapeIsFilled(Wn: Integer; Rule: TFillRule): Boolean;
begin
  case Rule of
    frNonZero: Result := Wn <> 0;
    frEvenOdd: Result := (Wn and 1) <> 0;
  end;
end;

procedure ShapeAreaTriangulate(var Area: TShapeArea);
var
  Holes: array of TPoint2fArray;
  Combined: TPoint2fArray;
  I: Integer;
begin
  SetLength(Area.Verts, 0);
  SetLength(Area.Tris, 0);
  if Length(Area.Contours) = 0 then Exit;
  if Length(Area.Contours) = 1 then
  begin
    Area.Verts := Area.Contours[0];
    Area.Tris := TriangulatePolygon(Area.Verts);
    Exit;
  end;
  SetLength(Holes, Length(Area.Contours) - 1);
  for I := 0 to High(Holes) do
    Holes[I] := Area.Contours[I + 1];
  Area.Tris := TriangulatePolygonWithHoles(Area.Contours[0], Holes, Combined);
  Area.Verts := Combined;
end;

function ShapeAreaNew(const Path: TSvgPath; Rule: TFillRule): TShapeArea;
var
  I, J, Cn: Integer;
begin
  Result.Rule := Rule;
  Result.HasBounds := False;
  SetLength(Result.Contours, 0);
  SetLength(Result.Verts, 0);
  SetLength(Result.Tris, 0);
  for I := 0 to High(Path.Subpaths) do
    if Length(Path.Subpaths[I].Points) >= 3 then
    begin
      Cn := Length(Result.Contours);
      SetLength(Result.Contours, Cn + 1);
      Result.Contours[Cn] := Path.Subpaths[I].Points;
    end;
  if Length(Result.Contours) = 0 then Exit;
  for I := 0 to High(Result.Contours) do
    for J := 0 to High(Result.Contours[I]) do
    begin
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
  ShapeAreaTriangulate(Result);
end;

function ShapeAreaContains(const Area: TShapeArea; X, Y: Single): Boolean;
var
  I, Wn: Integer;
begin
  if not Area.HasBounds then Exit(False);
  if (X < Area.BMinX) or (X > Area.BMaxX) or (Y < Area.BMinY) or (Y > Area.BMaxY) then
    Exit(False);
  Wn := 0;
  for I := 0 to High(Area.Contours) do
    Inc(Wn, ShapeWindingNumber(Area.Contours[I], X, Y));
  Result := ShapeIsFilled(Wn, Area.Rule);
end;

function ShapeAreaIsEmpty(const Area: TShapeArea): Boolean;
begin
  Result := Length(Area.Tris) = 0;
end;

function ParseSvgPath(const D: string; out Path: TSvgPath): Boolean;
var
  Idx, N: Integer;
  Cmd, UpperCmd: AnsiChar;
  Cur, StartPt, CtrlPt, C1, C2, ToPt: TPoint2f;
  CtrlKind: Integer; { 0=none, 1=cubic, 2=quad }
  AfterClose, Rel, Large, Sweep: Boolean;
  NumV, Rx, Ry, Ang: Single;

  function AtEnd: Boolean; inline;
  begin
    Result := Idx > N;
  end;

  function PeekChar: AnsiChar; inline;
  begin
    if Idx <= N then Result := D[Idx] else Result := #0;
  end;

  procedure SkipWs;
  begin
    while (Idx <= N) and (D[Idx] in [' ', #9, #10, #12, #13]) do
      Inc(Idx);
  end;

  procedure SkipCommaWs;
  begin
    SkipWs;
    if (Idx <= N) and (D[Idx] = ',') then
    begin
      Inc(Idx);
      SkipWs;
    end;
  end;

  function AtNumber: Boolean;
  begin
    Result := (Idx <= N) and (D[Idx] in ['0'..'9', '.', '-', '+']);
  end;

  function ParseNumber(out V: Single): Boolean;
  var
    StartPos, Mantissa, Mark, ErrCode: Integer;
    Sub: string;
    DVal: Double;
  begin
    StartPos := Idx;
    if (Idx <= N) and (D[Idx] in ['-', '+']) then Inc(Idx);
    Mantissa := 0;
    while (Idx <= N) and (D[Idx] in ['0'..'9']) do begin Inc(Idx); Inc(Mantissa); end;
    if (Idx <= N) and (D[Idx] = '.') then
    begin
      Inc(Idx);
      while (Idx <= N) and (D[Idx] in ['0'..'9']) do begin Inc(Idx); Inc(Mantissa); end;
    end;
    if Mantissa = 0 then
    begin
      Idx := StartPos;
      V := 0.0;
      Exit(False);
    end;
    if (Idx <= N) and (D[Idx] in ['e', 'E']) then
    begin
      Mark := Idx;
      Inc(Idx);
      if (Idx <= N) and (D[Idx] in ['-', '+']) then Inc(Idx);
      if (Idx > N) or not (D[Idx] in ['0'..'9']) then Idx := Mark
      else while (Idx <= N) and (D[Idx] in ['0'..'9']) do Inc(Idx);
    end;
    Sub := Copy(D, StartPos, Idx - StartPos);
    Val(Sub, DVal, ErrCode);
    if ErrCode <> 0 then
    begin
      V := 0.0;
      Exit(False);
    end;
    V := DVal;
    SkipCommaWs;
    Result := not IsNan(V) and not IsInfinite(V);
  end;

  function ParseFlag(out B: Boolean): Boolean;
  begin
    if Idx > N then Exit(False);
    if D[Idx] = '0' then B := False
    else if D[Idx] = '1' then B := True
    else Exit(False);
    Inc(Idx);
    SkipCommaWs;
    Result := True;
  end;

  function ParsePair(out Pt: TPoint2f): Boolean;
  begin
    Result := ParseNumber(Pt.X) and ParseNumber(Pt.Y);
  end;

  procedure EnsureOpen;
  begin
    if AfterClose then
    begin
      SvgPathMoveTo(Path, StartPt.X, StartPt.Y);
      AfterClose := False;
    end;
  end;

  function AddPt(const A, B: TPoint2f): TPoint2f; inline;
  begin
    Result.X := A.X + B.X;
    Result.Y := A.Y + B.Y;
  end;

  function ReflectPt(const About, OfPt: TPoint2f): TPoint2f; inline;
  begin
    Result.X := 2.0 * About.X - OfPt.X;
    Result.Y := 2.0 * About.Y - OfPt.Y;
  end;

var
  OriginPt: TPoint2f;
  NextCtrlKind: Integer;
  NextCtrlPt: TPoint2f;
begin
  Path := SvgPathNew;
  N := Length(D);
  Idx := 1;
  Cmd := #0;
  Cur := Pt2(0.0, 0.0);
  StartPt := Cur;
  CtrlPt := Cur;
  CtrlKind := 0;
  AfterClose := False;

  SkipWs;
  while not AtEnd do
  begin
    if PeekChar in ['A'..'Z', 'a'..'z'] then
    begin
      if (Length(Path.Subpaths) = 0) and not (PeekChar in ['M', 'm']) then
        Exit(False);
      Cmd := PeekChar;
      Inc(Idx);
      SkipWs;
    end
    else if (not AtNumber) or (Cmd in [#0, 'Z', 'z']) then
      Exit(False);

    Rel := Cmd in ['a'..'z'];
    if Rel then OriginPt := Cur else OriginPt := Pt2(0.0, 0.0);
    UpperCmd := UpCase(Cmd);
    NextCtrlKind := 0;
    NextCtrlPt := Pt2(0.0, 0.0);

    case UpperCmd of
      'M':
        begin
          if not ParsePair(ToPt) then Exit(False);
          Cur := AddPt(ToPt, OriginPt);
          StartPt := Cur;
          SvgPathMoveTo(Path, Cur.X, Cur.Y);
          AfterClose := False;
          if Rel then Cmd := 'l' else Cmd := 'L';
        end;
      'Z':
        begin
          SvgPathClose(Path);
          Cur := StartPt;
          AfterClose := True;
        end;
      'L':
        begin
          if not ParsePair(ToPt) then Exit(False);
          Cur := AddPt(ToPt, OriginPt);
          EnsureOpen;
          SvgPathLineTo(Path, Cur.X, Cur.Y);
        end;
      'H':
        begin
          if not ParseNumber(NumV) then Exit(False);
          Cur.X := NumV + OriginPt.X;
          EnsureOpen;
          SvgPathLineTo(Path, Cur.X, Cur.Y);
        end;
      'V':
        begin
          if not ParseNumber(NumV) then Exit(False);
          Cur.Y := NumV + OriginPt.Y;
          EnsureOpen;
          SvgPathLineTo(Path, Cur.X, Cur.Y);
        end;
      'C':
        begin
          if not (ParsePair(C1) and ParsePair(C2) and ParsePair(ToPt)) then Exit(False);
          C1 := AddPt(C1, OriginPt);
          C2 := AddPt(C2, OriginPt);
          Cur := AddPt(ToPt, OriginPt);
          EnsureOpen;
          SvgPathCubicTo(Path, C1.X, C1.Y, C2.X, C2.Y, Cur.X, Cur.Y);
          NextCtrlKind := 1;
          NextCtrlPt := C2;
        end;
      'S':
        begin
          if CtrlKind = 1 then C1 := ReflectPt(Cur, CtrlPt) else C1 := Cur;
          if not (ParsePair(C2) and ParsePair(ToPt)) then Exit(False);
          C2 := AddPt(C2, OriginPt);
          Cur := AddPt(ToPt, OriginPt);
          EnsureOpen;
          SvgPathCubicTo(Path, C1.X, C1.Y, C2.X, C2.Y, Cur.X, Cur.Y);
          NextCtrlKind := 1;
          NextCtrlPt := C2;
        end;
      'Q':
        begin
          if not (ParsePair(C1) and ParsePair(ToPt)) then Exit(False);
          C1 := AddPt(C1, OriginPt);
          Cur := AddPt(ToPt, OriginPt);
          EnsureOpen;
          SvgPathQuadTo(Path, C1.X, C1.Y, Cur.X, Cur.Y);
          NextCtrlKind := 2;
          NextCtrlPt := C1;
        end;
      'T':
        begin
          if CtrlKind = 2 then C1 := ReflectPt(Cur, CtrlPt) else C1 := Cur;
          if not ParsePair(ToPt) then Exit(False);
          Cur := AddPt(ToPt, OriginPt);
          EnsureOpen;
          SvgPathQuadTo(Path, C1.X, C1.Y, Cur.X, Cur.Y);
          NextCtrlKind := 2;
          NextCtrlPt := C1;
        end;
      'A':
        begin
          if not (ParseNumber(Rx) and ParseNumber(Ry) and ParseNumber(Ang)) then Exit(False);
          if not (ParseFlag(Large) and ParseFlag(Sweep)) then Exit(False);
          if not ParsePair(ToPt) then Exit(False);
          ToPt := AddPt(ToPt, OriginPt);
          EnsureOpen;
          if (Rx = 0.0) or (Ry = 0.0) then
            SvgPathLineTo(Path, ToPt.X, ToPt.Y)
          else if (Abs(ToPt.X - Cur.X) > 1e-6) or (Abs(ToPt.Y - Cur.Y) > 1e-6) then
            SvgPathArcTo(Path, Cur.X, Cur.Y, Rx, Ry, Ang, Large, Sweep, ToPt.X, ToPt.Y);
          Cur := ToPt;
        end;
    else
      Exit(False);
    end;

    CtrlKind := NextCtrlKind;
    CtrlPt := NextCtrlPt;
    SkipCommaWs;
  end;
  Result := True;
end;

function ShapeNew: TShape;
begin
  SetLength(Result.Ops, 0);
  Result.HasViewBox := False;
  Result.ViewBoxW := 0.0;
  Result.ViewBoxH := 0.0;
end;

procedure ShapeSetViewBox(var S: TShape; W, H: Single);
begin
  if (W > 0.0) and (H > 0.0) then
  begin
    S.HasViewBox := True;
    S.ViewBoxW := W;
    S.ViewBoxH := H;
  end
  else
    S.HasViewBox := False;
end;

procedure ShapeAddStroke(var S: TShape; const Points: array of TPoint2f;
  Closed: Boolean; Width: Single; Cap: TLineCap; const C: TShapeColor);
var
  N, I: Integer;
begin
  if (Length(Points) < 2) or (Width <= 0.0) then Exit;
  N := Length(S.Ops);
  SetLength(S.Ops, N + 1);
  S.Ops[N].Kind := sokStroke;
  SetLength(S.Ops[N].Points, Length(Points));
  for I := 0 to High(Points) do S.Ops[N].Points[I] := Points[I];
  S.Ops[N].Closed := Closed;
  S.Ops[N].Width := Width;
  S.Ops[N].Cap := Cap;
  S.Ops[N].Color := C;
end;

procedure ShapeAddLine(var S: TShape; AX, AY, BX, BY, Width: Single;
  Cap: TLineCap; const C: TShapeColor);
var
  Pts: array[0..1] of TPoint2f;
begin
  Pts[0] := Pt2(AX, AY);
  Pts[1] := Pt2(BX, BY);
  ShapeAddStroke(S, Pts, False, Width, Cap, C);
end;

procedure ShapeAddFill(var S: TShape; const Points: array of TPoint2f; const C: TShapeColor);
var
  N, I: Integer;
begin
  if Length(Points) < 3 then Exit;
  N := Length(S.Ops);
  SetLength(S.Ops, N + 1);
  S.Ops[N] := Default(TShapeOp);
  S.Ops[N].Kind := sokFill;
  SetLength(S.Ops[N].Points, Length(Points));
  for I := 0 to High(Points) do S.Ops[N].Points[I] := Points[I];
  S.Ops[N].Closed := True;
  S.Ops[N].Color := C;
end;

procedure ShapeAddFillWithHoles(var S: TShape; const Outer: array of TPoint2f;
  const Holes: array of TPoint2fArray; const C: TShapeColor);
var
  N, I, K: Integer;
begin
  if Length(Outer) < 3 then Exit;
  N := Length(S.Ops);
  SetLength(S.Ops, N + 1);
  S.Ops[N] := Default(TShapeOp);
  S.Ops[N].Kind := sokFill;
  SetLength(S.Ops[N].Points, Length(Outer));
  for I := 0 to High(Outer) do S.Ops[N].Points[I] := Outer[I];
  SetLength(S.Ops[N].Holes, Length(Holes));
  for I := 0 to High(Holes) do
  begin
    SetLength(S.Ops[N].Holes[I], Length(Holes[I]));
    for K := 0 to High(Holes[I]) do
      S.Ops[N].Holes[I][K] := Holes[I][K];
  end;
  S.Ops[N].Closed := True;
  S.Ops[N].Color := C;
end;

procedure ShapeAddRect(var S: TShape; X, Y, W, H, Radius: Single; const C: TShapeColor);
var
  N: Integer;
begin
  if (W <= 0.0) or (H <= 0.0) then Exit;
  N := Length(S.Ops);
  SetLength(S.Ops, N + 1);
  S.Ops[N].Kind := sokRect;
  S.Ops[N].RectX := X;
  S.Ops[N].RectY := Y;
  S.Ops[N].RectW := W;
  S.Ops[N].RectH := H;
  S.Ops[N].RectRadius := Max(0.0, Radius);
  S.Ops[N].Color := C;
end;

procedure ShapeAddStrokePath(var S: TShape; const P: TSvgPath; Width: Single;
  Cap: TLineCap; const C: TShapeColor);
var
  I: Integer;
begin
  for I := 0 to High(P.Subpaths) do
    ShapeAddStroke(S, P.Subpaths[I].Points, P.Subpaths[I].Closed, Width, Cap, C);
end;

procedure ShapeAddFillPath(var S: TShape; const P: TSvgPath; const C: TShapeColor);
var
  I: Integer;
begin
  for I := 0 to High(P.Subpaths) do
    ShapeAddFill(S, P.Subpaths[I].Points, C);
end;

function ShapeAddStrokeSvg(var S: TShape; const D: string; Width: Single;
  Cap: TLineCap; const C: TShapeColor): Boolean;
var
  P: TSvgPath;
begin
  Result := ParseSvgPath(D, P);
  if Length(P.Subpaths) > 0 then
    ShapeAddStrokePath(S, P, Width, Cap, C);
end;

function ShapeAddFillSvg(var S: TShape; const D: string; const C: TShapeColor): Boolean;
var
  P: TSvgPath;
begin
  Result := ParseSvgPath(D, P);
  if Length(P.Subpaths) > 0 then
    ShapeAddFillPath(S, P, C);
end;

end.
