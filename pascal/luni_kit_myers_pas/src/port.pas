unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-kit/src/diff/myers.rs: linear-space Myers O(ND)
  divide-and-conquer difference algorithm for Luni. Zero LCL dependencies. }

interface

uses
  SysUtils, Math;

type
  TDiffOpKind = (doEqual, doDelete, doInsert);

  TDiffOp = record
    Kind: TDiffOpKind;
    OldStart: Integer;
    NewStart: Integer;
    Len: Integer;
  end;

  TDiffOpArray = array of TDiffOp;
  TStringArray = array of string;

function ComputeMyersDiff(const A, B: array of string): TDiffOpArray;
function FormatMyersSummary(const Ops: TDiffOpArray): string;

implementation

const
  MYERS_MAX_D = 1024;

type
  TMyersVs = record
    F: array of Integer;
    B: array of Integer;
    Off: Integer;
  end;

function VIdx(const V: TMyersVs; K: Integer): Integer; inline;
begin
  Result := K + V.Off;
end;

function CommonPrefix(const A, B: array of string; A0, A1, B0, B1: Integer): Integer;
var
  Lim: Integer;
begin
  Lim := Min(A1 - A0, B1 - B0);
  Result := 0;
  while (Result < Lim) and (A[A0 + Result] = B[B0 + Result]) do
    Inc(Result);
end;

function CommonSuffix(const A, B: array of string; A0, A1, B0, B1: Integer): Integer;
var
  Lim: Integer;
begin
  Lim := Min(A1 - A0, B1 - B0);
  Result := 0;
  while (Result < Lim) and (A[A1 - 1 - Result] = B[B1 - 1 - Result]) do
    Inc(Result);
end;

function MiddleSnake(const A, B: array of string; A0, A1, B0, B1: Integer;
  var V: TMyersVs; out MidX, MidY: Integer): Boolean;
var
  XOff, XLim, YOff, YLim, DMin, DMax, FMid, BMid, FMin, FMax, BMin, BMax: Integer;
  OddDelta: Boolean;
  Step, D, Lo, Hi, X, Y, I, BestScore, BestX, BestD: Integer;
begin
  Result := False;
  MidX := A0;
  MidY := B0;
  XOff := A0; XLim := A1;
  YOff := B0; YLim := B1;
  DMin := XOff - YLim;
  DMax := XLim - YOff;
  FMid := XOff - YOff;
  BMid := XLim - YLim;
  FMin := FMid; FMax := FMid;
  BMin := BMid; BMax := BMid;
  OddDelta := ((FMid - BMid) and 1) <> 0;

  V.F[FMid + V.Off] := XOff;
  V.B[BMid + V.Off] := XLim;

  for Step := 1 to MYERS_MAX_D do
  begin
    if FMin > DMin then
    begin
      Dec(FMin);
      V.F[VIdx(V, FMin - 1)] := -1;
    end
    else
      Inc(FMin);

    if FMax < DMax then
    begin
      Inc(FMax);
      V.F[VIdx(V, FMax + 1)] := -1;
    end
    else
      Dec(FMax);

    D := FMax;
    while D >= FMin do
    begin
      Lo := V.F[VIdx(V, D - 1)];
      Hi := V.F[VIdx(V, D + 1)];
      if Lo >= Hi then X := Lo + 1 else X := Hi;
      Y := X - D;
      while (X < XLim) and (Y < YLim) and (A[X] = B[Y]) do
      begin
        Inc(X);
        Inc(Y);
      end;
      I := VIdx(V, D);
      V.F[I] := X;
      if OddDelta and (BMin <= D) and (D <= BMax) and (V.B[I] <= X) then
      begin
        X := EnsureRange(X, XOff, XLim);
        Y := EnsureRange(Y, YOff, YLim);
        if ((X <> XLim) or (Y <> YLim)) and ((X <> XOff) or (Y <> YOff)) then
        begin
          MidX := X;
          MidY := Y;
          Exit(True);
        end;
      end;
      Dec(D, 2);
    end;

    if BMin > DMin then
    begin
      Dec(BMin);
      V.B[VIdx(V, BMin - 1)] := MaxInt;
    end
    else
      Inc(BMin);

    if BMax < DMax then
    begin
      Inc(BMax);
      V.B[VIdx(V, BMax + 1)] := MaxInt;
    end
    else
      Dec(BMax);

    D := BMax;
    while D >= BMin do
    begin
      Lo := V.B[VIdx(V, D - 1)];
      Hi := V.B[VIdx(V, D + 1)];
      if Lo < Hi then X := Lo else X := Hi - 1;
      Y := X - D;
      while (XOff < X) and (YOff < Y) and (A[X - 1] = B[Y - 1]) do
      begin
        Dec(X);
        Dec(Y);
      end;
      I := VIdx(V, D);
      V.B[I] := X;
      if (not OddDelta) and (FMin <= D) and (D <= FMax) and (X <= V.F[I]) then
      begin
        X := EnsureRange(X, XOff, XLim);
        Y := EnsureRange(Y, YOff, YLim);
        if ((X <> XLim) or (Y <> YLim)) and ((X <> XOff) or (Y <> YOff)) then
        begin
          MidX := X;
          MidY := Y;
          Exit(True);
        end;
      end;
      Dec(D, 2);
    end;
  end;

  BestScore := -MaxInt;
  BestX := XOff;
  BestD := FMin;
  D := FMin;
  while D <= FMax do
  begin
    X := V.F[VIdx(V, D)];
    if 2 * X - D > BestScore then
    begin
      BestScore := 2 * X - D;
      BestX := X;
      BestD := D;
    end;
    Inc(D, 2);
  end;
  X := EnsureRange(BestX, XOff, XLim);
  Y := EnsureRange(BestX - BestD, YOff, YLim);
  if ((X <> XLim) or (Y <> YLim)) and ((X <> XOff) or (Y <> YOff)) then
  begin
    MidX := X;
    MidY := Y;
    Result := True;
  end;
end;

procedure Conquer(const A, B: array of string; A0, A1, B0, B1: Integer;
  var V: TMyersVs; var ChangedA, ChangedB: array of Boolean);
var
  P, S, K, MidX, MidY: Integer;
begin
  P := CommonPrefix(A, B, A0, A1, B0, B1);
  Inc(A0, P);
  Inc(B0, P);
  S := CommonSuffix(A, B, A0, A1, B0, B1);
  Dec(A1, S);
  Dec(B1, S);

  if A0 >= A1 then
  begin
    for K := B0 to B1 - 1 do ChangedB[K] := True;
  end
  else if B0 >= B1 then
  begin
    for K := A0 to A1 - 1 do ChangedA[K] := True;
  end
  else if MiddleSnake(A, B, A0, A1, B0, B1, V, MidX, MidY) then
  begin
    Conquer(A, B, A0, MidX, B0, MidY, V, ChangedA, ChangedB);
    Conquer(A, B, MidX, A1, MidY, B1, V, ChangedA, ChangedB);
  end
  else
  begin
    for K := A0 to A1 - 1 do ChangedA[K] := True;
    for K := B0 to B1 - 1 do ChangedB[K] := True;
  end;
end;

procedure AddOp(var Ops: TDiffOpArray; Kind: TDiffOpKind; OldIdx, NewIdx, Len: Integer);
var
  N: Integer;
begin
  N := Length(Ops);
  SetLength(Ops, N + 1);
  Ops[N].Kind := Kind;
  Ops[N].OldStart := OldIdx;
  Ops[N].NewStart := NewIdx;
  Ops[N].Len := Len;
end;

function ComputeMyersDiff(const A, B: array of string): TDiffOpArray;
var
  ChangedA, ChangedB: array of Boolean;
  V: TMyersVs;
  Size, I, J, SI, SJ, DI, DJ: Integer;
begin
  SetLength(Result, 0);
  SetLength(ChangedA, Length(A));
  SetLength(ChangedB, Length(B));
  if Length(ChangedA) > 0 then FillChar(ChangedA[0], Length(ChangedA), 0);
  if Length(ChangedB) > 0 then FillChar(ChangedB[0], Length(ChangedB), 0);

  Size := Length(A) + Length(B) + 3;
  SetLength(V.F, Size);
  SetLength(V.B, Size);
  V.Off := Length(B) + 1;
  Conquer(A, B, 0, Length(A), 0, Length(B), V, ChangedA, ChangedB);

  I := 0; J := 0;
  while (I < Length(ChangedA)) or (J < Length(ChangedB)) do
  begin
    SI := I; SJ := J;
    while (I < Length(ChangedA)) and (J < Length(ChangedB)) and
          (not ChangedA[I]) and (not ChangedB[J]) do
    begin
      Inc(I);
      Inc(J);
    end;
    if I > SI then AddOp(Result, doEqual, SI, SJ, I - SI);

    DI := I;
    while (I < Length(ChangedA)) and ChangedA[I] do Inc(I);
    if I > DI then AddOp(Result, doDelete, DI, 0, I - DI);

    DJ := J;
    while (J < Length(ChangedB)) and ChangedB[J] do Inc(J);
    if J > DJ then AddOp(Result, doInsert, 0, DJ, J - DJ);

    if (I = SI) and (J = SJ) then Break;
  end;
end;

function FormatMyersSummary(const Ops: TDiffOpArray): string;
var
  I: Integer;
  Tag: string;
begin
  Result := '';
  for I := 0 to High(Ops) do
  begin
    case Ops[I].Kind of
      doEqual:  Tag := 'E';
      doDelete: Tag := 'D';
      doInsert: Tag := 'I';
    end;
    if I > 0 then Result := Result + ',';
    Result := Result + Tag + IntToStr(Ops[I].Len);
  end;
end;

end.
