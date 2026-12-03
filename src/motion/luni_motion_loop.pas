unit luni_motion_loop;

{$mode objfpc}{$H+}

{ Periodic and finite phase-loop animations for opacity, scale, rotation, and
  slide (ported from crates/rune-motion/src/looping.rs). Differential-gated via
  pascal/luni_motion_loop_pas. Zero LCL dependencies. }

interface

uses
  SysUtils, Math;

type
  TLoopKind = (lkOpacity, lkScale, lkRotation, lkSlide);

  TLoopSpec = record
    Kind: TLoopKind;
    Period: Double;
    Delay: Double;
    LowVal: Single;
    HighVal: Single;
    FromX, FromY, ToX, ToY: Single;
    RepeatTimes: Integer; { <= 0 = infinite }
  end;

  TLuniLoopTrack = record
    Spec: TLoopSpec;
    SinceTime: Double;
    Phase0: Double;
    Amplitude: Single;
    Done: Boolean;
  end;

function LoopOpacitySpec(Period, Delay: Double; Low, High: Single): TLoopSpec;
function LoopScaleSpec(Period, Delay: Double; Low, High: Single): TLoopSpec;
function LoopRotationSpec(Period: Double): TLoopSpec;
function LoopSlideSpec(Period: Double; FromX, FromY, ToX, ToY: Single; RepeatTimes: Integer = 0): TLoopSpec;

function LoopTrackNew(const Spec: TLoopSpec; Now: Double): TLuniLoopTrack;
function LoopTrackPhase(const Track: TLuniLoopTrack; Now: Double): Double;
function LoopTrackActive(const Track: TLuniLoopTrack; Now: Double): Boolean;
procedure LoopTrackAdvance(var Track: TLuniLoopTrack; Dt: Double);
procedure LoopTrackFinish(var Track: TLuniLoopTrack);
function LoopTrackSampleScalar(const Track: TLuniLoopTrack; Now: Double): Single;
procedure LoopTrackSampleSlide(const Track: TLuniLoopTrack; Now: Double; out OX, OY: Single);

implementation

function Wrap01(X: Double): Double; inline;
begin
  Result := X - Floor(X);
  if Result < 0.0 then Result := Result + 1.0;
end;

function SmoothWave(P: Double): Double; inline;
var
  Tri: Double;
begin
  Tri := 1.0 - Abs(2.0 * P - 1.0);
  Result := Tri * Tri * (3.0 - 2.0 * Tri);
end;

function EaseInOutCubic(T: Double): Double; inline;
begin
  if T < 0.5 then Result := 4.0 * T * T * T
  else Result := 1.0 - Power(-2.0 * T + 2.0, 3) * 0.5;
end;

function LoopOpacitySpec(Period, Delay: Double; Low, High: Single): TLoopSpec;
begin
  Result := Default(TLoopSpec);
  Result.Kind := lkOpacity;
  Result.Period := Max(1e-4, Period);
  Result.Delay := Max(0.0, Delay);
  Result.LowVal := Low;
  Result.HighVal := High;
end;

function LoopScaleSpec(Period, Delay: Double; Low, High: Single): TLoopSpec;
begin
  Result := Default(TLoopSpec);
  Result.Kind := lkScale;
  Result.Period := Max(1e-4, Period);
  Result.Delay := Max(0.0, Delay);
  Result.LowVal := Low;
  Result.HighVal := High;
end;

function LoopRotationSpec(Period: Double): TLoopSpec;
begin
  Result := Default(TLoopSpec);
  Result.Kind := lkRotation;
  Result.Period := Max(1e-4, Period);
end;

function LoopSlideSpec(Period: Double; FromX, FromY, ToX, ToY: Single; RepeatTimes: Integer): TLoopSpec;
begin
  Result := Default(TLoopSpec);
  Result.Kind := lkSlide;
  Result.Period := Max(1e-4, Period);
  Result.FromX := FromX;
  Result.FromY := FromY;
  Result.ToX := ToX;
  Result.ToY := ToY;
  Result.RepeatTimes := RepeatTimes;
end;

function LoopTrackNew(const Spec: TLoopSpec; Now: Double): TLuniLoopTrack;
begin
  Result.Spec := Spec;
  Result.SinceTime := Now + Max(0.0, Spec.Delay);
  Result.Phase0 := 0.0;
  Result.Amplitude := 1.0;
  Result.Done := False;
end;

function LoopTrackPhase(const Track: TLuniLoopTrack; Now: Double): Double;
var
  Elapsed, Total: Double;
begin
  if Track.Done then Exit(1.0);
  if Now < Track.SinceTime then Exit(Track.Phase0);
  Elapsed := Now - Track.SinceTime;
  if Track.Spec.RepeatTimes > 0 then
  begin
    Total := Track.Spec.Period * Track.Spec.RepeatTimes;
    if Elapsed >= Total then Exit(1.0);
  end;
  Result := Wrap01(Track.Phase0 + Elapsed / Track.Spec.Period);
end;

function LoopTrackActive(const Track: TLuniLoopTrack; Now: Double): Boolean;
begin
  if Track.Done or (Track.Amplitude <= 0.0) then Exit(False);
  if Now < Track.SinceTime then Exit(False);
  if (Track.Spec.RepeatTimes > 0) and
     (Now >= Track.SinceTime + Track.Spec.Period * Track.Spec.RepeatTimes) then
    Exit(False);
  Result := True;
end;

procedure LoopTrackAdvance(var Track: TLuniLoopTrack; Dt: Double);
begin
  if (Track.Spec.RepeatTimes <= 0) and (not Track.Done) then
    Track.SinceTime := Track.SinceTime - Dt;
end;

procedure LoopTrackFinish(var Track: TLuniLoopTrack);
begin
  if Track.Spec.RepeatTimes > 0 then
    Track.Done := True;
end;

function LoopTrackSampleScalar(const Track: TLuniLoopTrack; Now: Double): Single;
var
  P, W: Double;
begin
  P := LoopTrackPhase(Track, Now);
  case Track.Spec.Kind of
    lkOpacity:
      begin
        W := SmoothWave(P);
        Result := Track.Spec.LowVal + (Track.Spec.HighVal - Track.Spec.LowVal) * Single(W);
      end;
    lkScale:
      begin
        W := SmoothWave(P);
        Result := 1.0 + ((Track.Spec.LowVal + (Track.Spec.HighVal - Track.Spec.LowVal) * Single(W)) - 1.0) * Track.Amplitude;
      end;
    lkRotation:
      Result := Single(P * 2.0 * Pi) * Track.Amplitude;
  else
    Result := Single(P);
  end;
end;

procedure LoopTrackSampleSlide(const Track: TLuniLoopTrack; Now: Double; out OX, OY: Single);
var
  P, E: Double;
begin
  P := LoopTrackPhase(Track, Now);
  E := EaseInOutCubic(P);
  OX := (Track.Spec.FromX + (Track.Spec.ToX - Track.Spec.FromX) * Single(E)) * Track.Amplitude;
  OY := (Track.Spec.FromY + (Track.Spec.ToY - Track.Spec.FromY) * Single(E)) * Track.Amplitude;
end;

end.
