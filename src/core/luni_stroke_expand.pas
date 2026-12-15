unit luni_stroke_expand;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math, luni_stroke_tri;

type
  TContourList = luni_stroke_tri.TContourList;

type
  TLineCap = (lcButt, lcRound, lcSquare);
  TLineJoin = (ljMiter, ljRound, ljBevel);

const
  DEFAULT_MITER_LIMIT = 4.0;
  MAX_MITER_LIMIT = 1024.0;
  MAX_STROKE_DASH_ARRAY = 64;
  MAX_STROKE_WIDTH = 65536.0;
  MAX_STROKE_COORD = 16777216.0;
  MAX_STROKE_SPAN = 262144.0;
  GEOM_EPS = 1e-9;
  DASH_EPS = 1e-12;
  MAX_STROKE_DASH_SEGMENTS = 2048;

type
  TDashPiece = record
    Pts: TPtArr;
    Closed: Boolean;
    DotDirX, DotDirY: Double;
  end;
  TDashPieceArr = array of TDashPiece;
  TDashSubpaths = (dsSolid, dsEmpty, dsPieces);

function DashPolyline(const Points: TPtArr; Closed: Boolean;
  const Dash: array of Single; Offset: Single; Cap: TLineCap;
  out Sub: TDashSubpaths): TDashPieceArr;

function ExpandStroke(const Points: array of TPt; Closed: Boolean; Width: Single;
  Cap: TLineCap; Join: TLineJoin; MiterLimit: Single;
  const Dash: array of Single; DashOffset: Single;
  out Verts: TPtArr; out Tris: TTriArr): Boolean;

implementation

const
  ARC_TOLERANCE = 0.15;
  MAX_CIRCLE_STEPS = 64;
  PI2 = 6.283185307179586;

function Dist2(const A, B: TPt): Double; inline;
begin
  Result := Sqr(Double(B.X - A.X)) + Sqr(Double(B.Y - A.Y));
end;

function Hypot2(Dx, Dy: Double): Double; inline;
begin
  Result := Sqrt(Dx * Dx + Dy * Dy);
end;

function IsFiniteD(V: Double): Boolean; inline;
begin
  Result := not (IsNaN(V) or IsInfinite(V));
end;

function OffsetP(const P: TPt; Nx, Ny, Hw: Double): TPt; inline;
begin
  Result.X := P.X + Nx * Hw;
  Result.Y := P.Y + Ny * Hw;
end;

function ArcSteps(R, Sweep: Double): Integer;
var
  MinS, MaxS, TolS: Integer;
  Dth: Double;
begin
  if (R <= 0) or (Sweep <= 1e-4) then Exit(1);
  MinS := Max(1, Ceil(Sweep / (Pi * 0.25)));
  MaxS := Max(1, Ceil((Sweep / PI2) * MAX_CIRCLE_STEPS));
  Dth := 2 * ArcCos(Max(-1, Min(1, 1 - ARC_TOLERANCE / R)));
  if Dth > 1e-4 then TolS := Ceil(Sweep / Dth) else TolS := MaxS;
  Result := TolS;
  if Result < MinS then Result := MinS;
  if Result > MaxS then Result := MaxS;
  if Result > MAX_CIRCLE_STEPS then Result := MAX_CIRCLE_STEPS;
end;

procedure AppendArc(var Poly: TPtArr; const Center: TPt; Ux, Uy, Sweep, Hw: Double);
var
  Steps, I: Integer;
  A0, Ang, C, S: Double;
begin
  Steps := ArcSteps(Hw, Sweep);
  if Steps <= 1 then Exit;
  A0 := ArcTan2(Uy, Ux);
  for I := 1 to Steps - 1 do
  begin
    Ang := A0 + Sweep * I / Steps;
    SinCos(Ang, S, C);
    SetLength(Poly, Length(Poly) + 1);
    Poly[High(Poly)] := OffsetP(Center, C, S, Hw);
  end;
end;

function ExpandDot(const Center: TPt; Dx, Dy, Hw: Double; Cap: TLineCap): TContourList;
var
  Len, Lx, Ly, Nx, Ny: Double;
  Steps, I: Integer;
  Ang, C, S: Double;
begin
  SetLength(Result, 0);
  case Cap of
    lcButt: ;
    lcSquare:
    begin
      Len := Hypot2(Dx, Dy);
      if Len > GEOM_EPS then begin Lx := Dx / Len; Ly := Dy / Len; end
      else begin Lx := 1; Ly := 0; end;
      Nx := -Ly; Ny := Lx;
      SetLength(Result, 1);
      SetLength(Result[0], 4);
      Result[0][0] := OffsetP(Center, -Lx - Nx, -Ly - Ny, Hw);
      Result[0][1] := OffsetP(Center, Lx - Nx, Ly - Ny, Hw);
      Result[0][2] := OffsetP(Center, Lx + Nx, Ly + Ny, Hw);
      Result[0][3] := OffsetP(Center, -Lx + Nx, -Ly + Ny, Hw);
    end;
    lcRound:
    begin
      Steps := Max(8, ArcSteps(Hw, PI2));
      SetLength(Result, 1);
      SetLength(Result[0], Steps);
      for I := 0 to Steps - 1 do
      begin
        Ang := PI2 * I / Steps;
        SinCos(Ang, S, C);
        Result[0][I] := OffsetP(Center, C, S, Hw);
      end;
    end;
  end;
end;

procedure PushInnerJoin(var Poly: TPtArr; const Pivot: TPt; In1X, In1Y, In2X, In2Y: Double;
  AbsCross, Dot, Len1, Len2, Hw: Double);
var
  Denom, K, Mx, My: Double;
begin
  Denom := 1.0 + Dot;
  if (Denom > 1e-12) and ((Hw * AbsCross) / Denom < 0.49 * Min(Len1, Len2)) then
  begin
    K := Hw / Denom;
    Mx := Pivot.X + (In1X + In2X) * K;
    My := Pivot.Y + (In1Y + In2Y) * K;
    if (not IsNaN(Mx)) and (not IsNaN(My)) then
    begin
      SetLength(Poly, Length(Poly) + 1);
      Poly[High(Poly)].X := Mx;
      Poly[High(Poly)].Y := My;
      Exit;
    end;
  end;
  SetLength(Poly, Length(Poly) + 1);
  Poly[High(Poly)] := OffsetP(Pivot, In1X, In1Y, Hw);
  SetLength(Poly, Length(Poly) + 1);
  Poly[High(Poly)] := Pivot;
  SetLength(Poly, Length(Poly) + 1);
  Poly[High(Poly)] := OffsetP(Pivot, In2X, In2Y, Hw);
end;

procedure PushOuterJoin(var Poly: TPtArr; const Pivot: TPt; Ox1, Oy1, Ox2, Oy2, Dot, Hw: Double;
  Join: TLineJoin; MiterLimit: Double);
var
  Denom, K, Mx, My, Cross, Sweep: Double;
begin
  if Join = ljMiter then
  begin
    Denom := 1.0 + Dot;
    if (Denom > 1e-12) and (Denom * MiterLimit * MiterLimit >= 2.0) then
    begin
      K := Hw / Denom;
      Mx := Pivot.X + (Ox1 + Ox2) * K;
      My := Pivot.Y + (Oy1 + Oy2) * K;
      if (not IsNaN(Mx)) and (not IsNaN(My)) then
      begin
        SetLength(Poly, Length(Poly) + 1);
        Poly[High(Poly)].X := Mx;
        Poly[High(Poly)].Y := My;
        Exit;
      end;
    end;
  end;
  SetLength(Poly, Length(Poly) + 1);
  Poly[High(Poly)] := OffsetP(Pivot, Ox1, Oy1, Hw);
  if Join = ljRound then
  begin
    Cross := Ox1 * Oy2 - Oy1 * Ox2;
    Sweep := ArcTan2(Cross, Ox1 * Ox2 + Oy1 * Oy2);
    if Sweep < 0 then Sweep := Sweep + PI2;
    if Sweep > 1e-4 then AppendArc(Poly, Pivot, Ox1, Oy1, Sweep, Hw);
  end;
  SetLength(Poly, Length(Poly) + 1);
  Poly[High(Poly)] := OffsetP(Pivot, Ox2, Oy2, Hw);
end;

function ExpandOpenSolid(const Clean: array of TPt; Hw: Double; Cap: TLineCap; Join: TLineJoin;
  MiterLimit: Double): TPtArr;
var
  M, I, Last: Integer;
  Starts: array of TPt;
  Dx, Dy, Len: array of Double;
  RNx, RNy, LNx, LNy: array of Double;
  Poly: TPtArr;
  P0, Pm: TPt;
  Ox1, Oy1, Ox2, Oy2, Dot, Cross: Double;

  procedure CapExt(var Nx, Ny: Double; Dxi, Dyi: Double; S: Double);
  begin
    if Cap = lcSquare then begin Nx := Nx + Dxi * S; Ny := Ny + Dyi * S; end;
  end;

begin
  SetLength(Result, 0);
  M := Length(Clean) - 1;
  if M < 1 then Exit;
  SetLength(Starts, M);
  SetLength(Dx, M);
  SetLength(Dy, M);
  SetLength(Len, M);
  SetLength(RNx, M);
  SetLength(RNy, M);
  SetLength(LNx, M);
  SetLength(LNy, M);
  for I := 0 to M - 1 do
  begin
    Starts[I] := Clean[I];
    Dx[I] := Clean[I + 1].X - Clean[I].X;
    Dy[I] := Clean[I + 1].Y - Clean[I].Y;
    Len[I] := Hypot2(Dx[I], Dy[I]);
    if Len[I] <= GEOM_EPS then Continue;
    Dx[I] := Dx[I] / Len[I];
    Dy[I] := Dy[I] / Len[I];
    RNx[I] := Dy[I];
    RNy[I] := -Dx[I];
    LNx[I] := -Dy[I];
    LNy[I] := Dx[I];
  end;
  Last := M - 1;
  P0 := Clean[0];
  Pm := Clean[High(Clean)];
  SetLength(Poly, 0);
  Ox2 := RNx[0]; Oy2 := RNy[0];
  CapExt(Ox2, Oy2, Dx[0], Dy[0], -1);
  SetLength(Poly, 1);
  Poly[0] := OffsetP(P0, Ox2, Oy2, Hw);
  for I := 1 to Last do
  begin
    Cross := Dx[I - 1] * Dy[I] - Dy[I - 1] * Dx[I];
    Dot := Dx[I - 1] * Dx[I] + Dy[I - 1] * Dy[I];
    Ox1 := RNx[I - 1]; Oy1 := RNy[I - 1];
    Ox2 := RNx[I]; Oy2 := RNy[I];
    if Cross > GEOM_EPS then
      PushOuterJoin(Poly, Starts[I], Ox1, Oy1, Ox2, Oy2, Dot, Hw, Join, MiterLimit)
    else if Cross < -GEOM_EPS then
      PushInnerJoin(Poly, Starts[I], RNx[I - 1], RNy[I - 1], RNx[I], RNy[I],
        -Cross, Dot, Len[I - 1], Len[I], Hw)
    else if Dot < 0 then
    begin
      SetLength(Poly, Length(Poly) + 1);
      Poly[High(Poly)] := OffsetP(Starts[I], Ox1, Oy1, Hw);
      if Join = ljRound then AppendArc(Poly, Starts[I], Ox1, Oy1, Pi, Hw);
      SetLength(Poly, Length(Poly) + 1);
      Poly[High(Poly)] := OffsetP(Starts[I], Ox2, Oy2, Hw);
    end
    else
    begin
      SetLength(Poly, Length(Poly) + 1);
      Poly[High(Poly)] := OffsetP(Starts[I], Ox2, Oy2, Hw);
    end;
  end;
  Ox2 := RNx[Last]; Oy2 := RNy[Last];
  CapExt(Ox2, Oy2, Dx[Last], Dy[Last], 1);
  SetLength(Poly, Length(Poly) + 1);
  Poly[High(Poly)] := OffsetP(Pm, Ox2, Oy2, Hw);
  if Cap = lcRound then AppendArc(Poly, Pm, RNx[Last], RNy[Last], Pi, Hw);
  Ox2 := LNx[Last]; Oy2 := LNy[Last];
  CapExt(Ox2, Oy2, Dx[Last], Dy[Last], 1);
  SetLength(Poly, Length(Poly) + 1);
  Poly[High(Poly)] := OffsetP(Pm, Ox2, Oy2, Hw);
  for I := Last downto 1 do
  begin
    Cross := Dx[I - 1] * Dy[I] - Dy[I - 1] * Dx[I];
    Dot := Dx[I - 1] * Dx[I] + Dy[I - 1] * Dy[I];
    if Cross < -GEOM_EPS then
      PushOuterJoin(Poly, Starts[I], LNx[I], LNy[I], LNx[I - 1], LNy[I - 1], Dot, Hw, Join, MiterLimit)
    else if Cross > GEOM_EPS then
      PushInnerJoin(Poly, Starts[I], LNx[I], LNy[I], LNx[I - 1], LNy[I - 1],
        Cross, Dot, Len[I - 1], Len[I], Hw)
    else if Dot < 0 then
    begin
      SetLength(Poly, Length(Poly) + 1);
      Poly[High(Poly)] := OffsetP(Starts[I], LNx[I], LNy[I], Hw);
      SetLength(Poly, Length(Poly) + 1);
      Poly[High(Poly)] := Starts[I];
      SetLength(Poly, Length(Poly) + 1);
      Poly[High(Poly)] := OffsetP(Starts[I], LNx[I - 1], LNy[I - 1], Hw);
    end
    else
    begin
      SetLength(Poly, Length(Poly) + 1);
      Poly[High(Poly)] := OffsetP(Starts[I], LNx[I], LNy[I], Hw);
    end;
  end;
  Ox2 := LNx[0]; Oy2 := LNy[0];
  CapExt(Ox2, Oy2, Dx[0], Dy[0], -1);
  SetLength(Poly, Length(Poly) + 1);
  Poly[High(Poly)] := OffsetP(P0, Ox2, Oy2, Hw);
  if Cap = lcRound then AppendArc(Poly, P0, LNx[0], LNy[0], Pi, Hw);
  Result := Poly;
end;

function CleanClosedRing(var Clean: TPtArr): Integer;
begin
  Result := Length(Clean);
  while (Result > 1) and (Dist2(Clean[0], Clean[Result - 1]) <= GEOM_EPS * GEOM_EPS) do
    Dec(Result);
  if Result < Length(Clean) then
    SetLength(Clean, Result);
  Result := Length(Clean);
end;

function ExpandClosedSolid(const Clean: TPtArr; Hw: Double; Join: TLineJoin;
  MiterLimit: Double): TContourList;
var
  N, M, I, Prev: Integer;
  Starts: array of TPt;
  Dx, Dy, Len: array of Double;
  RNx, RNy, LNx, LNy: array of Double;
  Right, Left, Poly: TPtArr;
  Cross, Dot: Double;
  SegDx, SegDy, EdgeLen: Double;
  StartPt: TPt;

  procedure PushRight(var OutPoly: TPtArr; APrev, ACur: Integer);
  begin
    Cross := Dx[APrev] * Dy[ACur] - Dy[APrev] * Dx[ACur];
    Dot := Dx[APrev] * Dx[ACur] + Dy[APrev] * Dy[ACur];
    if Cross > GEOM_EPS then
      PushOuterJoin(OutPoly, Starts[ACur], RNx[APrev], RNy[APrev], RNx[ACur], RNy[ACur],
        Dot, Hw, Join, MiterLimit)
    else if Cross < -GEOM_EPS then
      PushInnerJoin(OutPoly, Starts[ACur], RNx[APrev], RNy[APrev], RNx[ACur], RNy[ACur],
        -Cross, Dot, Len[APrev], Len[ACur], Hw)
    else if Dot < 0 then
    begin
      SetLength(OutPoly, Length(OutPoly) + 1);
      OutPoly[High(OutPoly)] := OffsetP(Starts[ACur], RNx[APrev], RNy[APrev], Hw);
      if Join = ljRound then AppendArc(OutPoly, Starts[ACur], RNx[APrev], RNy[APrev], Pi, Hw);
      SetLength(OutPoly, Length(OutPoly) + 1);
      OutPoly[High(OutPoly)] := OffsetP(Starts[ACur], RNx[ACur], RNy[ACur], Hw);
    end;
  end;

  procedure PushLeft(var OutPoly: TPtArr; APrev, ACur: Integer);
  begin
    Cross := Dx[APrev] * Dy[ACur] - Dy[APrev] * Dx[ACur];
    Dot := Dx[APrev] * Dx[ACur] + Dy[APrev] * Dy[ACur];
    if Cross < -GEOM_EPS then
      PushOuterJoin(OutPoly, Starts[ACur], LNx[ACur], LNy[ACur], LNx[APrev], LNy[APrev],
        Dot, Hw, Join, MiterLimit)
    else if Cross > GEOM_EPS then
      PushInnerJoin(OutPoly, Starts[ACur], LNx[ACur], LNy[ACur], LNx[APrev], LNy[APrev],
        Cross, Dot, Len[APrev], Len[ACur], Hw)
    else if Dot < 0 then
    begin
      SetLength(OutPoly, Length(OutPoly) + 1);
      OutPoly[High(OutPoly)] := OffsetP(Starts[ACur], LNx[ACur], LNy[ACur], Hw);
      SetLength(OutPoly, Length(OutPoly) + 1);
      OutPoly[High(OutPoly)] := Starts[ACur];
      SetLength(OutPoly, Length(OutPoly) + 1);
      OutPoly[High(OutPoly)] := OffsetP(Starts[ACur], LNx[APrev], LNy[APrev], Hw);
    end;
  end;

begin
  SetLength(Result, 0);
  if Length(Clean) < 3 then Exit;
  N := Length(Clean);
  SetLength(Starts, 0);
  SetLength(Dx, 0);
  SetLength(Dy, 0);
  SetLength(Len, 0);
  SetLength(RNx, 0);
  SetLength(RNy, 0);
  SetLength(LNx, 0);
  SetLength(LNy, 0);
  for I := 0 to N - 1 do
  begin
    StartPt := Clean[I];
    SegDx := Clean[(I + 1) mod N].X - StartPt.X;
    SegDy := Clean[(I + 1) mod N].Y - StartPt.Y;
    EdgeLen := Hypot2(SegDx, SegDy);
    if EdgeLen <= GEOM_EPS then Continue;
    M := Length(Starts);
    SetLength(Starts, M + 1);
    SetLength(Dx, M + 1);
    SetLength(Dy, M + 1);
    SetLength(Len, M + 1);
    SetLength(RNx, M + 1);
    SetLength(RNy, M + 1);
    SetLength(LNx, M + 1);
    SetLength(LNy, M + 1);
    Starts[M] := StartPt;
    Dx[M] := SegDx / EdgeLen;
    Dy[M] := SegDy / EdgeLen;
    Len[M] := EdgeLen;
    RNx[M] := Dy[M];
    RNy[M] := -Dx[M];
    LNx[M] := -Dy[M];
    LNy[M] := Dx[M];
  end;
  M := Length(Starts);
  if M = 0 then
  begin
    Result := ExpandDot(Clean[0], 1, 0, Hw, lcButt);
    Exit;
  end;
  SetLength(Right, 0);
  for I := 0 to M - 1 do
  begin
    Prev := (I + M - 1) mod M;
    PushRight(Right, Prev, I);
  end;
  SetLength(Left, 0);
  for I := M - 1 downto 0 do
  begin
    Prev := (I + M - 1) mod M;
    PushLeft(Left, Prev, I);
  end;
  SetLength(Result, 0);
  if Length(Right) >= 3 then
  begin
    SetLength(Result, 1);
    Result[0] := Right;
  end;
  if Length(Left) >= 3 then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Left;
  end;
  if Length(Result) = 0 then
  begin
    Poly := ExpandOpenSolid(Clean, Hw, lcButt, Join, MiterLimit);
    if Length(Poly) >= 3 then
    begin
      SetLength(Result, 1);
      Result[0] := Poly;
    end;
  end;
end;

function LerpPt(const A, B: TPt; T: Double): TPt; inline;
begin
  Result.X := A.X + (B.X - A.X) * T;
  Result.Y := A.Y + (B.Y - A.Y) * T;
end;

procedure InitialDashState(const Dash: array of Single; Period, Offset: Double;
  out DashIdx: Integer; out Rem: Double);
var
  Phase, Len: Double;
  I: Integer;
begin
  Phase := Offset - Floor(Offset / Period) * Period;
  if Phase < 0 then Phase := Phase + Period;
  if (not IsFiniteD(Phase)) or (Phase >= Period) then
  begin DashIdx := 0; Rem := Dash[0]; Exit; end;
  if Phase <= DASH_EPS then
  begin DashIdx := 0; Rem := Dash[0]; Exit; end;
  for I := 0 to High(Dash) do
  begin
    Len := Dash[I];
    if Phase < Len then
    begin DashIdx := I; Rem := Len - Phase; Exit; end;
    Phase := Phase - Len;
    if Phase <= DASH_EPS then
    begin DashIdx := (I + 1) mod (High(Dash) + 1); Rem := Dash[DashIdx]; Exit; end;
  end;
  DashIdx := 0;
  Rem := Dash[0];
end;

function DashAllOnZero(const Dash: array of Single): Boolean;
var
  I: Integer;
begin
  Result := True;
  I := 0;
  while I <= High(Dash) do
  begin
    if Dash[I] <> 0 then Exit(False);
    Inc(I, 2);
  end;
end;

function DashPolyline(const Points: TPtArr; Closed: Boolean;
  const Dash: array of Single; Offset: Single; Cap: TLineCap;
  out Sub: TDashSubpaths): TDashPieceArr;
var
  N, EdgeCount, I, DashIdx, PC, ZeroGuard: Integer;
  Period, TotalLen, EdgeLen, Walked, Step, Rem: Double;
  StartedOn, EndedOn, FinishedOn, IsOn: Boolean;
  AllOnZero: Boolean;
  A, B, P0, P1, LastPt: TPt;
  DirX, DirY, EstSeg: Double;
  Cur: TPtArr;
  HasCur: Boolean;
  DotPiece: TDashPiece;
  Pieces: TDashPieceArr;

  { FPC: Exit in a nested procedure terminates DashPolyline — use nested functions instead. }
  function FlushCurOpen: Boolean;
  begin
    Result := True;
    if not HasCur then Exit;
    if Length(Cur) < 2 then
    begin
      SetLength(Cur, 0);
      HasCur := False;
      Exit;
    end;
    if PC >= MAX_STROKE_DASH_SEGMENTS then
    begin
      Sub := dsSolid;
      SetLength(Pieces, 0);
      Result := False;
      Exit;
    end;
    SetLength(Pieces, PC + 1);
    Pieces[PC].Pts := Cur;
    Pieces[PC].Closed := False;
    Pieces[PC].DotDirX := DirX;
    Pieces[PC].DotDirY := DirY;
    Inc(PC);
    SetLength(Cur, 0);
    HasCur := False;
  end;

  function PushDotAt(const Pos: TPt): Boolean;
  begin
    Result := True;
    if Cap = lcButt then Exit;
    if PC >= MAX_STROKE_DASH_SEGMENTS then
    begin
      Sub := dsSolid;
      SetLength(Pieces, 0);
      Result := False;
      Exit;
    end;
    DotPiece.Pts := nil;
    SetLength(DotPiece.Pts, 1);
    DotPiece.Pts[0] := Pos;
    DotPiece.Closed := False;
    DotPiece.DotDirX := DirX;
    DotPiece.DotDirY := DirY;
    SetLength(Pieces, PC + 1);
    Pieces[PC] := DotPiece;
    Inc(PC);
  end;

begin
  SetLength(Pieces, 0);
  SetLength(Result, 0);
  Sub := dsPieces;
  if (Length(Dash) < 2) or ((Length(Dash) mod 2) <> 0) or (IsNaN(Offset)) or (IsInfinite(Offset)) then
  begin Sub := dsSolid; Exit; end;
  Period := 0;
  for I := 0 to High(Dash) do Period := Period + Dash[I];
  if (not IsFiniteD(Period)) or (Period <= 0) then
  begin Sub := dsSolid; Exit; end;
  AllOnZero := DashAllOnZero(Dash);
  if AllOnZero and (Cap = lcButt) then
  begin Sub := dsEmpty; Exit; end;

  N := Length(Points);
  if Closed then EdgeCount := N else EdgeCount := N - 1;
  if EdgeCount < 1 then
  begin Sub := dsEmpty; Exit; end;

  TotalLen := 0;
  for I := 0 to EdgeCount - 1 do
  begin
    A := Points[I];
    B := Points[(I + 1) mod N];
    EdgeLen := Hypot2(B.X - A.X, B.Y - A.Y);
    if not IsFiniteD(EdgeLen) then
    begin Sub := dsSolid; Exit; end;
    TotalLen := TotalLen + EdgeLen;
    if not IsFiniteD(TotalLen) then
    begin Sub := dsSolid; Exit; end;
  end;

  InitialDashState(Dash, Period, Offset, DashIdx, Rem);
  if TotalLen <= DASH_EPS then
  begin
    if (DashIdx mod 2) = 0 then
    begin
      if Cap <> lcButt then Sub := dsSolid else Sub := dsEmpty;
    end
    else Sub := dsEmpty;
    Exit;
  end;

  EstSeg := (TotalLen / Period) * (Length(Dash) / 2);
  if (not IsFiniteD(EstSeg)) or (EstSeg > MAX_STROKE_DASH_SEGMENTS) then
  begin
    if AllOnZero and (Cap = lcButt) then Sub := dsEmpty else Sub := dsSolid;
    Exit;
  end;

  StartedOn := ((DashIdx mod 2) = 0) and (Rem > DASH_EPS);
  PC := 0;
  HasCur := False;
  DirX := 1;
  DirY := 0;
  LastPt := Points[0];

  for I := 0 to EdgeCount - 1 do
  begin
    A := Points[I];
    B := Points[(I + 1) mod N];
    EdgeLen := Hypot2(B.X - A.X, B.Y - A.Y);
    if EdgeLen <= DASH_EPS then Continue;
    DirX := (B.X - A.X) / EdgeLen;
    DirY := (B.Y - A.Y) / EdgeLen;
    LastPt := B;
    Walked := 0;
    while Walked < EdgeLen - DASH_EPS do
    begin
      IsOn := (DashIdx mod 2) = 0;
      if Rem <= DASH_EPS then
      begin
        ZeroGuard := 0;
        while (Rem <= DASH_EPS) and (ZeroGuard < Length(Dash)) do
        begin
          if IsOn and (not HasCur) then
            if not PushDotAt(LerpPt(A, B, Walked / EdgeLen)) then
            begin Result := Pieces; Exit; end;
          if Sub = dsSolid then begin Result := Pieces; Exit; end;
          DashIdx := (DashIdx + 1) mod Length(Dash);
          Rem := Dash[DashIdx];
          IsOn := (DashIdx mod 2) = 0;
          Inc(ZeroGuard);
        end;
        if Rem <= DASH_EPS then
        begin Sub := dsSolid; SetLength(Pieces, 0); Result := Pieces; Exit; end;
        Continue;
      end;

      Step := Rem;
      if Step > EdgeLen - Walked then Step := EdgeLen - Walked;
      P0 := LerpPt(A, B, Walked / EdgeLen);
      P1 := LerpPt(A, B, (Walked + Step) / EdgeLen);
      if IsOn then
      begin
        if not HasCur then
        begin
          SetLength(Cur, 1);
          Cur[0] := P0;
          HasCur := True;
        end;
        if Dist2(Cur[High(Cur)], P1) > DASH_EPS * DASH_EPS then
        begin
          SetLength(Cur, Length(Cur) + 1);
          Cur[High(Cur)] := P1;
        end;
      end;
      Walked := Walked + Step;
      Rem := Rem - Step;
      if Rem <= DASH_EPS then
      begin
        FinishedOn := IsOn;
        DashIdx := (DashIdx + 1) mod Length(Dash);
        Rem := Dash[DashIdx];
        if FinishedOn and (Rem > DASH_EPS) and HasCur then
          if not FlushCurOpen then begin Result := Pieces; Exit; end;
      end;
    end;
  end;

  EndedOn := HasCur and (Length(Cur) >= 2);
  if HasCur and (Length(Cur) >= 2) then
  begin
    if not FlushCurOpen then begin Result := Pieces; Exit; end;
  end
  else if (not Closed) and ((DashIdx mod 2) = 0) and (Rem <= DASH_EPS) and
    (Dash[DashIdx] <= DASH_EPS) and (Cap <> lcButt) and (PC < MAX_STROKE_DASH_SEGMENTS) then
  begin
    DotPiece.Pts := nil;
    SetLength(DotPiece.Pts, 1);
    DotPiece.Pts[0] := LastPt;
    DotPiece.Closed := False;
    DotPiece.DotDirX := DirX;
    DotPiece.DotDirY := DirY;
    SetLength(Pieces, PC + 1);
    Pieces[PC] := DotPiece;
    Inc(PC);
  end;

  if Closed and StartedOn and EndedOn and (Length(Pieces) = 1) then
  begin
    if (Length(Pieces[0].Pts) >= 3) and
       (Dist2(Pieces[0].Pts[0], Pieces[0].Pts[High(Pieces[0].Pts)]) <= GEOM_EPS * GEOM_EPS) then
    begin
      SetLength(Pieces[0].Pts, Length(Pieces[0].Pts) - 1);
      Pieces[0].Closed := True;
    end;
  end
  else if Closed and StartedOn and EndedOn and (Length(Pieces) >= 2) then
  begin
    if (Length(Pieces[0].Pts) >= 2) and (Length(Pieces[High(Pieces)].Pts) >= 2) then
    begin
      Cur := Pieces[0].Pts;
      if Dist2(Pieces[High(Pieces)].Pts[High(Pieces[High(Pieces)].Pts)], Cur[0]) <= GEOM_EPS * GEOM_EPS then
      begin
        if Length(Cur) > 1 then
          for I := 1 to High(Cur) do
          begin
            SetLength(Pieces[High(Pieces)].Pts, Length(Pieces[High(Pieces)].Pts) + 1);
            Pieces[High(Pieces)].Pts[High(Pieces[High(Pieces)].Pts)] := Cur[I];
          end;
      end
      else
        for I := 0 to High(Cur) do
        begin
          SetLength(Pieces[High(Pieces)].Pts, Length(Pieces[High(Pieces)].Pts) + 1);
          Pieces[High(Pieces)].Pts[High(Pieces[High(Pieces)].Pts)] := Cur[I];
        end;
      for I := 1 to High(Pieces) do
        Pieces[I - 1] := Pieces[I];
      SetLength(Pieces, Length(Pieces) - 1);
    end;
  end;

  Result := Pieces;
  if Length(Result) = 0 then Sub := dsEmpty;
end;

function DashOpenLine(const Clean: array of TPt; const Dash: array of Single; Offset: Single;
  Cap: TLineCap): TDashPieceArr;
var
  Pts: TPtArr;
  Sub: TDashSubpaths;
  I: Integer;
begin
  SetLength(Pts, Length(Clean));
  for I := 0 to High(Clean) do Pts[I] := Clean[I];
  Result := DashPolyline(Pts, False, Dash, Offset, Cap, Sub);
  if Sub = dsSolid then SetLength(Result, 0);
  if Sub = dsEmpty then SetLength(Result, 0);
end;

function ExpandStroke(const Points: array of TPt; Closed: Boolean; Width: Single;
  Cap: TLineCap; Join: TLineJoin; MiterLimit: Single;
  const Dash: array of Single; DashOffset: Single;
  out Verts: TPtArr; out Tris: TTriArr): Boolean;
var
  Clean: TPtArr;
  I, J: Integer;
  MinX, MaxX, MinY, MaxY, Span, Hw, ML: Double;
  AnchorX, AnchorY: Double;
  Local: array of TPt;
  Pieces: TDashPieceArr;
  Contours: TContourList;
  Ribbon: TPtArr;
  RibbonPts: TPtArr;
  ClosedLoops: TContourList;
  DotLoops: TContourList;
  DashSub: TDashSubpaths;
  K: Integer;
begin
  SetLength(Verts, 0);
  SetLength(Tris, 0);
  Result := False;
  if Length(Points) < 2 then Exit;
  if (IsNaN(Width)) or (IsInfinite(Width)) or (Width <= 0) or (Width > MAX_STROKE_WIDTH) then Exit;
  MinX := 1e30; MaxX := -1e30; MinY := 1e30; MaxY := -1e30;
  for I := 0 to High(Points) do
  begin
    if (IsNaN(Points[I].X)) or (IsInfinite(Points[I].X)) or
       (IsNaN(Points[I].Y)) or (IsInfinite(Points[I].Y)) then Exit;
    if (Abs(Points[I].X) > MAX_STROKE_COORD) or (Abs(Points[I].Y) > MAX_STROKE_COORD) then Exit;
    MinX := Min(MinX, Points[I].X);
    MaxX := Max(MaxX, Points[I].X);
    MinY := Min(MinY, Points[I].Y);
    MaxY := Max(MaxY, Points[I].Y);
  end;
  Span := Max(MaxX - MinX, MaxY - MinY);
  if Span > MAX_STROKE_SPAN then Exit;
  Hw := Width * 0.5;
  ML := MiterLimit;
  if (IsNaN(ML)) or (IsInfinite(ML)) or (ML < 1) then ML := DEFAULT_MITER_LIMIT;
  if ML > MAX_MITER_LIMIT then ML := MAX_MITER_LIMIT;

  SetLength(Clean, Length(Points));
  for I := 0 to High(Points) do Clean[I] := Points[I];
  if (Length(Clean) = 2) and (Dist2(Clean[0], Clean[1]) <= GEOM_EPS * GEOM_EPS) then
  begin
    Contours := ExpandDot(Clean[0], 1, 0, Hw, Cap);
    if Length(Contours) = 0 then Exit(True);
    Tris := TriangulateCompound(Contours, Verts);
    Exit(True);
  end;

  AnchorX := MinX + (MaxX - MinX) * 0.5;
  AnchorY := MinY + (MaxY - MinY) * 0.5;
  SetLength(Local, Length(Clean));
  for I := 0 to High(Clean) do
  begin
    Local[I].X := Clean[I].X - AnchorX;
    Local[I].Y := Clean[I].Y - AnchorY;
  end;

  if Length(Dash) >= 2 then
  begin
    Pieces := DashPolyline(Local, Closed, Dash, DashOffset, Cap, DashSub);
    case DashSub of
      dsEmpty: Exit(True);
      dsSolid:
        begin
          SetLength(Pieces, 1);
          Pieces[0].Pts := Local;
          Pieces[0].Closed := Closed;
          Pieces[0].DotDirX := 1;
          Pieces[0].DotDirY := 0;
        end;
    end;
  end
  else
  begin
    SetLength(Pieces, 1);
    Pieces[0].Pts := Local;
    Pieces[0].Closed := Closed;
    Pieces[0].DotDirX := 1;
    Pieces[0].DotDirY := 0;
  end;

  if Length(Pieces) = 0 then Exit(True);
  SetLength(Contours, 0);
  for I := 0 to High(Pieces) do
  begin
    if Length(Pieces[I].Pts) = 1 then
    begin
      DotLoops := ExpandDot(Pieces[I].Pts[0], Pieces[I].DotDirX, Pieces[I].DotDirY, Hw, Cap);
      for K := 0 to High(DotLoops) do
      begin
        Ribbon := DotLoops[K];
        if Length(Ribbon) < 3 then Continue;
        for J := 0 to High(Ribbon) do
        begin
          Ribbon[J].X := Ribbon[J].X + AnchorX;
          Ribbon[J].Y := Ribbon[J].Y + AnchorY;
        end;
        SetLength(Contours, Length(Contours) + 1);
        Contours[High(Contours)] := Ribbon;
      end;
      Continue;
    end;
    if Pieces[I].Closed then
    begin
      RibbonPts := Pieces[I].Pts;
      CleanClosedRing(RibbonPts);
      if Length(RibbonPts) < 3 then Continue;
      ClosedLoops := ExpandClosedSolid(RibbonPts, Hw, Join, ML);
      for K := 0 to High(ClosedLoops) do
      begin
        Ribbon := ClosedLoops[K];
        if Length(Ribbon) < 3 then Continue;
        for J := 0 to High(Ribbon) do
        begin
          Ribbon[J].X := Ribbon[J].X + AnchorX;
          Ribbon[J].Y := Ribbon[J].Y + AnchorY;
        end;
        SetLength(Contours, Length(Contours) + 1);
        Contours[High(Contours)] := Ribbon;
      end;
      Continue;
    end;
    Ribbon := ExpandOpenSolid(Pieces[I].Pts, Hw, Cap, Join, ML);
    if Length(Ribbon) < 3 then Continue;
    for J := 0 to High(Ribbon) do
    begin
      Ribbon[J].X := Ribbon[J].X + AnchorX;
      Ribbon[J].Y := Ribbon[J].Y + AnchorY;
    end;
    SetLength(Contours, Length(Contours) + 1);
    Contours[High(Contours)] := Ribbon;
  end;
  if Length(Contours) = 0 then Exit(True);
  Tris := TriangulateCompound(Contours, Verts);
  Result := True;
end;

end.