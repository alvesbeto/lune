unit luni_motion_gesture;

{$mode objfpc}{$H+}

{ Port of crates/rune-motion/src/gesture.rs for Luni.
  Direct manipulation: velocity tracking, UIKit fling projection, and rubber-banding. }

interface

uses
  SysUtils, Math;

const
  DECEL_NORMAL: Single = 0.998;
  DECEL_FAST: Single = 0.99;
  GESTURE_SAMPLES = 20;

type
  TVelocityTracker = record
    T: array[0..GESTURE_SAMPLES - 1] of Double;
    X: array[0..GESTURE_SAMPLES - 1] of Single;
    Len: Integer;
    Head: Integer;
  end;

function GestureProject(X, V, Rate: Single): Single;
function RubberBandWith(Overshoot, Dimension, C: Single): Single;
function RubberBand(Overshoot, Dimension: Single): Single;
function RubberBandClamp(X, MinVal, MaxVal, Dimension: Single): Single;

procedure VelocityTrackerInit(out Tr: TVelocityTracker);
procedure VelocityTrackerAdd(var Tr: TVelocityTracker; TimeSec: Double; Value: Single);
procedure VelocityTrackerReset(var Tr: TVelocityTracker);
function VelocityTrackerVelocity(const Tr: TVelocityTracker): Single;

implementation

function GestureProject(X, V, Rate: Single): Single;
begin
  Result := X + (V / 1000.0) * Rate / (1.0 - Rate);
end;

function RubberBandWith(Overshoot, Dimension, C: Single): Single;
var
  AX, Y: Single;
begin
  if Dimension <= 0.0 then Exit(0.0);
  AX := Abs(Overshoot);
  Y := (1.0 - 1.0 / (AX * C / Dimension + 1.0)) * Dimension;
  if Overshoot < 0.0 then
    Result := -Y
  else if Overshoot > 0.0 then
    Result := Y
  else
    Result := 0.0;
end;

function RubberBand(Overshoot, Dimension: Single): Single;
begin
  Result := RubberBandWith(Overshoot, Dimension, 0.55);
end;

function RubberBandClamp(X, MinVal, MaxVal, Dimension: Single): Single;
begin
  if X < MinVal then
    Result := MinVal + RubberBand(X - MinVal, Dimension)
  else if X > MaxVal then
    Result := MaxVal + RubberBand(X - MaxVal, Dimension)
  else
    Result := X;
end;

procedure VelocityTrackerInit(out Tr: TVelocityTracker);
begin
  Tr := Default(TVelocityTracker);
end;

procedure VelocityTrackerAdd(var Tr: TVelocityTracker; TimeSec: Double; Value: Single);
begin
  Tr.T[Tr.Head] := TimeSec;
  Tr.X[Tr.Head] := Value;
  Tr.Head := (Tr.Head + 1) mod GESTURE_SAMPLES;
  if Tr.Len < GESTURE_SAMPLES then
    Inc(Tr.Len);
end;

procedure VelocityTrackerReset(var Tr: TVelocityTracker);
begin
  Tr.Len := 0;
end;

function VelocityTrackerVelocity(const Tr: TVelocityTracker): Single;
const
  HORIZON: Double = 0.100;
  STOP_GAP: Double = 0.040;
var
  Newest, K, I, N: Integer;
  TNew, PrevT, TimeVal, SumT, MeanT, VarT, SumX, MeanX, Cov, Dt: Double;
  Idx: array[0..GESTURE_SAMPLES - 1] of Integer;
begin
  Result := 0.0;
  if Tr.Len < 2 then Exit;

  Newest := (Tr.Head + GESTURE_SAMPLES - 1) mod GESTURE_SAMPLES;
  TNew := Tr.T[Newest];
  N := 0;
  PrevT := TNew;
  for K := 0 to Tr.Len - 1 do
  begin
    I := (Newest + GESTURE_SAMPLES - K) mod GESTURE_SAMPLES;
    TimeVal := Tr.T[I];
    if (TNew - TimeVal > HORIZON) or (PrevT - TimeVal > STOP_GAP) then
      Break;
    Idx[N] := I;
    Inc(N);
    PrevT := TimeVal;
  end;

  if N < 2 then Exit;
  SumT := 0.0;
  SumX := 0.0;
  for K := 0 to N - 1 do
  begin
    SumT := SumT + (Tr.T[Idx[K]] - TNew);
    SumX := SumX + Tr.X[Idx[K]];
  end;
  MeanT := SumT / N;
  MeanX := SumX / N;

  VarT := 0.0;
  Cov := 0.0;
  for K := 0 to N - 1 do
  begin
    Dt := (Tr.T[Idx[K]] - TNew) - MeanT;
    VarT := VarT + Dt * Dt;
    Cov := Cov + Dt * (Tr.X[Idx[K]] - MeanX);
  end;
  if VarT > 1e-12 then
    Result := Cov / VarT;
end;

end.
