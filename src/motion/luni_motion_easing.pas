unit luni_motion_easing;

{$mode objfpc}{$H+}

{ Port of crates/rune-motion/src/easing.rs for Luni.
  Timing curves for tweens: CSS cubic-bezier(), steps(), linear(), and piecewise linear(). }

interface

uses
  Math;

type
  TStepPosition = (spStart, spEnd, spNone, spBoth);
  TEasingKind = (ekLinear, ekCubicBezier, ekSteps, ekPiecewise);

  TCubicBezier = record
    X1, Y1, X2, Y2: Single;
  end;

  TPiecewiseStop = record
    X, Y: Single;
  end;

  TEasing = record
    Kind: TEasingKind;
    Bezier: TCubicBezier;
    StepCount: Word;
    StepPos: TStepPosition;
    Stops: array of TPiecewiseStop;
  end;

function CubicBezierNew(X1, Y1, X2, Y2: Single): TCubicBezier;
function CubicBezierEvalWithSlope(const B: TCubicBezier; X: Single; out Slope: Single): Single;

function EasingLinear: TEasing;
function EasingCubic(X1, Y1, X2, Y2: Single): TEasing;
function EasingSteps(Count: Word; Pos: TStepPosition): TEasing;
function EasingPiecewise(const Stops: array of TPiecewiseStop): TEasing;

function EasingEase: TEasing;
function EasingEaseIn: TEasing;
function EasingEaseOut: TEasing;
function EasingEaseInOut: TEasing;
function EasingEnter: TEasing;
function EasingExit: TEasing;
function EasingOvershoot: TEasing;
function EasingDrawOn: TEasing;

function EasingEval(const E: TEasing; X: Single): Single;
function EasingEvalWithSlope(const E: TEasing; X: Single; out Slope: Single): Single;

implementation

procedure BezierCoeffs(A1, A2: Single; out A, B, C: Single); inline;
begin
  C := 3.0 * A1;
  B := 3.0 * (A2 - A1) - C;
  A := 1.0 - C - B;
end;

function CubicBezierNew(X1, Y1, X2, Y2: Single): TCubicBezier;
begin
  if X1 < 0.0 then X1 := 0.0
  else if X1 > 1.0 then X1 := 1.0;
  if X2 < 0.0 then X2 := 0.0
  else if X2 > 1.0 then X2 := 1.0;
  Result.X1 := X1;
  Result.Y1 := Y1;
  Result.X2 := X2;
  Result.Y2 := Y2;
end;

function BezierSlopeAt(const B: TCubicBezier; T: Single): Single;
var
  Ax, Bx, Cx, Ay, By, Cy, Dx, Dy: Single;
begin
  BezierCoeffs(B.X1, B.X2, Ax, Bx, Cx);
  BezierCoeffs(B.Y1, B.Y2, Ay, By, Cy);
  Dx := (3.0 * Ax * T + 2.0 * Bx) * T + Cx;
  Dy := (3.0 * Ay * T + 2.0 * By) * T + Cy;
  if Abs(Dx) < 1e-6 then
  begin
    if Dy = 0.0 then Exit(0.0);
    if Dy > 0.0 then Exit(1e3) else Exit(-1e3);
  end;
  Result := Dy / Dx;
end;

function BezierSolveT(const B: TCubicBezier; X: Single): Single;
const
  EPS: Single = 1e-7;
var
  Ax, Bx, Cx, T, Err, D, Lo, Hi, V: Single;
  I: Integer;
begin
  BezierCoeffs(B.X1, B.X2, Ax, Bx, Cx);
  T := X;
  for I := 0 to 7 do
  begin
    Err := ((Ax * T + Bx) * T + Cx) * T - X;
    if Abs(Err) < EPS then
      Exit(T);
    D := (3.0 * Ax * T + 2.0 * Bx) * T + Cx;
    if Abs(D) < 1e-6 then
      Break;
    T := T - Err / D;
  end;
  Lo := 0.0;
  Hi := 1.0;
  T := X;
  for I := 0 to 39 do
  begin
    V := ((Ax * T + Bx) * T + Cx) * T;
    if Abs(V - X) < EPS then
      Break;
    if X > V then
      Lo := T
    else
      Hi := T;
    T := (Lo + Hi) * 0.5;
  end;
  Result := T;
end;

function CubicBezierEvalWithSlope(const B: TCubicBezier; X: Single; out Slope: Single): Single;
var
  T, Ay, By, Cy: Single;
begin
  if X <= 0.0 then
  begin
    Slope := BezierSlopeAt(B, 0.0);
    Exit(0.0);
  end;
  if X >= 1.0 then
  begin
    Slope := BezierSlopeAt(B, 1.0);
    Exit(1.0);
  end;
  T := BezierSolveT(B, X);
  BezierCoeffs(B.Y1, B.Y2, Ay, By, Cy);
  Result := ((Ay * T + By) * T + Cy) * T;
  Slope := BezierSlopeAt(B, T);
end;

function EvalSteps(X: Single; N: Word; Pos: TStepPosition): Single;
var
  NF, StepVal, Jumps: Single;
begin
  if X >= 1.0 then
    Exit(1.0);
  if (X <= 0.0) and not (Pos in [spStart, spBoth]) then
    Exit(0.0);
  if N < 1 then
    N := 1;
  NF := N;
  if X < 0.0 then
    StepVal := 0.0
  else
    StepVal := Floor(X * NF);
  if Pos in [spStart, spBoth] then
    StepVal := StepVal + 1.0;
  case Pos of
    spStart, spEnd: Jumps := NF;
    spBoth: Jumps := NF + 1.0;
    spNone: Jumps := Max(NF - 1.0, 1.0);
  end;
  Result := Min(StepVal, Jumps) / Jumps;
  if Result < 0.0 then Result := 0.0
  else if Result > 1.0 then Result := 1.0;
end;

function EvalPiecewise(X: Single; const Stops: array of TPiecewiseStop; out Slope: Single): Single;
var
  N, Lo, Hi, Mid, Idx: Integer;
  X0, Y0, X1, Y1, Dx: Single;
begin
  N := Length(Stops);
  if N = 0 then
  begin
    Slope := 1.0;
    Exit(X);
  end;
  if N = 1 then
  begin
    Slope := 0.0;
    Exit(Stops[0].Y);
  end;
  if X < Stops[0].X then X := Stops[0].X
  else if X > Stops[N - 1].X then X := Stops[N - 1].X;

  Lo := 0;
  Hi := N;
  while Lo < Hi do
  begin
    Mid := Lo + (Hi - Lo) div 2;
    if Stops[Mid].X <= X then
      Lo := Mid + 1
    else
      Hi := Mid;
  end;
  Idx := Lo;
  if Idx < 1 then Idx := 1
  else if Idx > N - 1 then Idx := N - 1;

  X0 := Stops[Idx - 1].X;
  Y0 := Stops[Idx - 1].Y;
  X1 := Stops[Idx].X;
  Y1 := Stops[Idx].Y;
  Dx := X1 - X0;
  if Dx <= 0.0 then
  begin
    Slope := 0.0;
    Exit(Y1);
  end;
  Slope := (Y1 - Y0) / Dx;
  Result := Y0 + (X - X0) * Slope;
end;

function EasingLinear: TEasing;
begin
  Result := Default(TEasing);
  Result.Kind := ekLinear;
end;

function EasingCubic(X1, Y1, X2, Y2: Single): TEasing;
begin
  Result := Default(TEasing);
  Result.Kind := ekCubicBezier;
  Result.Bezier := CubicBezierNew(X1, Y1, X2, Y2);
end;

function EasingSteps(Count: Word; Pos: TStepPosition): TEasing;
begin
  Result := Default(TEasing);
  Result.Kind := ekSteps;
  Result.StepCount := Count;
  Result.StepPos := Pos;
end;

function EasingPiecewise(const Stops: array of TPiecewiseStop): TEasing;
var
  I: Integer;
begin
  Result := Default(TEasing);
  Result.Kind := ekPiecewise;
  SetLength(Result.Stops, Length(Stops));
  for I := 0 to High(Stops) do
    Result.Stops[I] := Stops[I];
end;

function EasingEase: TEasing; begin Result := EasingCubic(0.25, 0.1, 0.25, 1.0); end;
function EasingEaseIn: TEasing; begin Result := EasingCubic(0.42, 0.0, 1.0, 1.0); end;
function EasingEaseOut: TEasing; begin Result := EasingCubic(0.0, 0.0, 0.58, 1.0); end;
function EasingEaseInOut: TEasing; begin Result := EasingCubic(0.42, 0.0, 0.58, 1.0); end;
function EasingEnter: TEasing; begin Result := EasingCubic(0.2, 0.8, 0.2, 1.0); end;
function EasingExit: TEasing; begin Result := EasingCubic(0.4, 0.0, 1.0, 1.0); end;
function EasingOvershoot: TEasing; begin Result := EasingCubic(0.34, 1.45, 0.64, 1.0); end;
function EasingDrawOn: TEasing; begin Result := EasingCubic(0.45, 0.0, 0.2, 1.0); end;

function EasingEval(const E: TEasing; X: Single): Single;
var
  UnusedSlope: Single;
begin
  Result := EasingEvalWithSlope(E, X, UnusedSlope);
end;

function EasingEvalWithSlope(const E: TEasing; X: Single; out Slope: Single): Single;
begin
  case E.Kind of
    ekLinear:
      begin
        Slope := 1.0;
        Result := X;
      end;
    ekCubicBezier:
      Result := CubicBezierEvalWithSlope(E.Bezier, X, Slope);
    ekSteps:
      begin
        Slope := 0.0;
        Result := EvalSteps(X, E.StepCount, E.StepPos);
      end;
    ekPiecewise:
      Result := EvalPiecewise(X, E.Stops, Slope);
  end;
end;

end.
