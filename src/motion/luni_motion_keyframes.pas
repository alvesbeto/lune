unit luni_motion_keyframes;

{$mode objfpc}{$H+}

{ Keyframe tracks (Linear, Eased, Cubic Catmull-Rom, Spring, Move) and sequence
  stagger timing for Luni (ported from crates/rune-motion/src/keyframes.rs & sequence.rs).
  Differential-gated via pascal/luni_motion_keyframes_pas. Zero LCL dependencies. }

interface

uses
  SysUtils, Math, luni_motion_easing, luni_motion_spring;

type
  TKeyframeKind = (kfLinear, kfSpring, kfCubic, kfMove);

  TKeyframeSpec = record
    Kind: TKeyframeKind;
    Value: Single;
    Duration: Single;
    X1, Y1, X2, Y2: Single;
    Stiffness, Damping, Mass: Single;
  end;

  TKeyframeTrack = record
    Delay: Single;
    RepeatCount: Integer;
    Frames: array of TKeyframeSpec;
  end;

function KeyframeTrackNew: TKeyframeTrack;
procedure KeyframeAddLinear(var Track: TKeyframeTrack; Value, Duration: Single);
procedure KeyframeAddEased(var Track: TKeyframeTrack; Value, Duration: Single; const E: TEasing);
procedure KeyframeAddCubic(var Track: TKeyframeTrack; Value, Duration: Single);
procedure KeyframeAddSpring(var Track: TKeyframeTrack; Value, Duration: Single; const S: TSpring);
procedure KeyframeAddMove(var Track: TKeyframeTrack; Value: Single);
function KeyframePassDuration(const Track: TKeyframeTrack): Single;
function KeyframeTotalDuration(const Track: TKeyframeTrack): Single;
function KeyframeEvaluate(const Track: TKeyframeTrack; InitialVal: Single; TimeSec: Double): Single;
function StaggerDelay(Index: Integer; StepSec: Single): Single;

implementation

function EvalBezierX(T, X1, X2: Single): Single;
var
  U: Single;
begin
  U := 1.0 - T;
  Result := 3.0 * U * U * T * X1 + 3.0 * U * T * T * X2 + T * T * T;
end;

function EvalBezierY(T, Y1, Y2: Single): Single;
var
  U: Single;
begin
  U := 1.0 - T;
  Result := 3.0 * U * U * T * Y1 + 3.0 * U * T * T * Y2 + T * T * T;
end;

function SolveBezier(X, X1, Y1, X2, Y2: Single): Single;
var
  Lo, Hi, Mid, GX: Single;
  Iter: Integer;
begin
  if X <= 0.0 then Exit(0.0);
  if X >= 1.0 then Exit(1.0);
  if (Abs(X1 - Y1) < 1e-6) and (Abs(X2 - Y2) < 1e-6) and (Abs(X1 - 0.0) < 1e-6) and (Abs(X2 - 1.0) < 1e-6) then
    Exit(X);
  Lo := 0.0; Hi := 1.0;
  for Iter := 0 to 19 do
  begin
    Mid := (Lo + Hi) * 0.5;
    GX := EvalBezierX(Mid, X1, X2);
    if GX < X then Lo := Mid else Hi := Mid;
  end;
  Result := EvalBezierY((Lo + Hi) * 0.5, Y1, Y2);
end;

function EvalHermite(P0, V0, P1, V1, Dur, U: Single): Single;
var
  U2, U3, H00, H10, H01, H11: Single;
begin
  U2 := U * U;
  U3 := U2 * U;
  H00 := 2.0 * U3 - 3.0 * U2 + 1.0;
  H10 := U3 - 2.0 * U2 + U;
  H01 := -2.0 * U3 + 3.0 * U2;
  H11 := U3 - U2;
  Result := H00 * P0 + H10 * (Dur * V0) + H01 * P1 + H11 * (Dur * V1);
end;

function EvalSpringScalar(FromVal, ToVal, V0, K, C, M, T: Single): Single;
var
  Y0, W0, Zeta, Wd, A, B, ExpT: Double;
begin
  if T <= 0.0 then Exit(FromVal);
  if M <= 1e-6 then M := 1.0;
  Y0 := Double(FromVal) - Double(ToVal);
  W0 := Sqrt(Double(K) / Double(M));
  if W0 <= 1e-9 then Exit(ToVal);
  Zeta := Double(C) / (2.0 * Sqrt(Double(K) * Double(M)));
  if Zeta < 0.999 then
  begin
    Wd := W0 * Sqrt(1.0 - Zeta * Zeta);
    A := Y0;
    B := (Double(V0) + Zeta * W0 * Y0) / Wd;
    ExpT := Exp(-Zeta * W0 * Double(T));
    Result := Single(Double(ToVal) + ExpT * (A * Cos(Wd * T) + B * Sin(Wd * T)));
  end
  else
  begin
    ExpT := Exp(-W0 * Double(T));
    Result := Single(Double(ToVal) + ExpT * (Y0 + (Double(V0) + W0 * Y0) * Double(T)));
  end;
end;

function KeyframeTrackNew: TKeyframeTrack;
begin
  Result.Delay := 0.0;
  Result.RepeatCount := 1;
  SetLength(Result.Frames, 0);
end;

procedure KeyframeAddLinear(var Track: TKeyframeTrack; Value, Duration: Single);
begin
  KeyframeAddEased(Track, Value, Duration, EasingLinear);
end;

procedure KeyframeAddEased(var Track: TKeyframeTrack; Value, Duration: Single; const E: TEasing);
var
  N: Integer;
begin
  N := Length(Track.Frames);
  SetLength(Track.Frames, N + 1);
  Track.Frames[N].Kind := kfLinear;
  Track.Frames[N].Value := Value;
  Track.Frames[N].Duration := Max(0.0, Duration);
  if E.Kind = ekCubicBezier then
  begin
    Track.Frames[N].X1 := E.Bezier.X1; Track.Frames[N].Y1 := E.Bezier.Y1;
    Track.Frames[N].X2 := E.Bezier.X2; Track.Frames[N].Y2 := E.Bezier.Y2;
  end
  else
  begin
    Track.Frames[N].X1 := 0.0; Track.Frames[N].Y1 := 0.0;
    Track.Frames[N].X2 := 1.0; Track.Frames[N].Y2 := 1.0;
  end;
end;

procedure KeyframeAddCubic(var Track: TKeyframeTrack; Value, Duration: Single);
var
  N: Integer;
begin
  N := Length(Track.Frames);
  SetLength(Track.Frames, N + 1);
  Track.Frames[N].Kind := kfCubic;
  Track.Frames[N].Value := Value;
  Track.Frames[N].Duration := Max(0.0, Duration);
end;

procedure KeyframeAddSpring(var Track: TKeyframeTrack; Value, Duration: Single; const S: TSpring);
var
  N: Integer;
begin
  N := Length(Track.Frames);
  SetLength(Track.Frames, N + 1);
  Track.Frames[N].Kind := kfSpring;
  Track.Frames[N].Value := Value;
  if Duration > 0.0 then
    Track.Frames[N].Duration := Duration
  else
    Track.Frames[N].Duration := Max(0.0, S.Duration);
  Track.Frames[N].Stiffness := SpringStiffness(S);
  Track.Frames[N].Damping := SpringDamping(S);
  Track.Frames[N].Mass := 1.0;
end;

procedure KeyframeAddMove(var Track: TKeyframeTrack; Value: Single);
var
  N: Integer;
begin
  N := Length(Track.Frames);
  SetLength(Track.Frames, N + 1);
  Track.Frames[N].Kind := kfMove;
  Track.Frames[N].Value := Value;
  Track.Frames[N].Duration := 0.0;
end;

function KeyframePassDuration(const Track: TKeyframeTrack): Single;
var
  I: Integer;
begin
  Result := 0.0;
  for I := 0 to High(Track.Frames) do
    Result := Result + Max(0.0, Track.Frames[I].Duration);
end;

function KeyframeTotalDuration(const Track: TKeyframeTrack): Single;
var
  Rep: Integer;
begin
  Rep := Track.RepeatCount;
  if Rep < 1 then Rep := 1;
  Result := Track.Delay + KeyframePassDuration(Track) * Rep;
end;

function KeyframeEvaluate(const Track: TKeyframeTrack; InitialVal: Single; TimeSec: Double): Single;
var
  N, Rep, R, K: Integer;
  T, PassDur, LocalT, PrevVal, CurVel, Dur, U, NextM: Single;
  F, NextF: TKeyframeSpec;
begin
  N := Length(Track.Frames);
  if N = 0 then Exit(InitialVal);
  if TimeSec <= Track.Delay then Exit(InitialVal);

  Rep := Track.RepeatCount;
  if Rep < 1 then Rep := 1;
  PassDur := KeyframePassDuration(Track);
  T := Single(TimeSec - Track.Delay);
  if (PassDur <= 0.0) or (T >= PassDur * Rep) then
    Exit(Track.Frames[N - 1].Value);

  PrevVal := InitialVal;
  CurVel := 0.0;
  for R := 0 to Rep - 1 do
  begin
    if T >= PassDur then
    begin
      T := T - PassDur;
      PrevVal := Track.Frames[N - 1].Value;
      CurVel := 0.0;
      Continue;
    end;
    LocalT := T;
    for K := 0 to N - 1 do
    begin
      F := Track.Frames[K];
      Dur := Max(0.0, F.Duration);
      if (F.Kind = kfMove) or (Dur <= 1e-7) then
      begin
        PrevVal := F.Value;
        CurVel := 0.0;
        Continue;
      end;
      NextM := 0.0;
      if F.Kind = kfCubic then
      begin
        if K + 1 < N then
        begin
          NextF := Track.Frames[K + 1];
          if NextF.Kind = kfCubic then
            NextM := (NextF.Value - PrevVal) / Max(1e-6, Dur + NextF.Duration);
        end
        else if (Rep > 1) and (Track.Frames[0].Kind = kfCubic) then
        begin
          NextF := Track.Frames[0];
          NextM := (NextF.Value - PrevVal) / Max(1e-6, Dur + NextF.Duration);
        end;
      end;

      if LocalT <= Dur then
      begin
        U := LocalT / Dur;
        case F.Kind of
          kfLinear:
            Exit(PrevVal + (F.Value - PrevVal) * SolveBezier(U, F.X1, F.Y1, F.X2, F.Y2));
          kfCubic:
            Exit(EvalHermite(PrevVal, CurVel, F.Value, NextM, Dur, U));
          kfSpring:
            Exit(EvalSpringScalar(PrevVal, F.Value, CurVel, F.Stiffness, F.Damping, F.Mass, LocalT));
        else
          Exit(F.Value);
        end;
      end;
      LocalT := LocalT - Dur;
      PrevVal := F.Value;
      if F.Kind = kfCubic then CurVel := NextM else CurVel := 0.0;
    end;
  end;
  Result := Track.Frames[N - 1].Value;
end;

function StaggerDelay(Index: Integer; StepSec: Single): Single;
begin
  if Index <= 0 then Result := 0.0
  else Result := Index * Max(0.0, StepSec);
end;

end.
