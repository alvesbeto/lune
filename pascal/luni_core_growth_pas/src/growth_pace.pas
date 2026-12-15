unit growth_pace;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/growth/pace.rs — constants, Pace::Climbing, GrowTrack::climb. }

interface

uses
  SysUtils, Math;

const
  PACE_SUBSTEP: Single = 1.0 / 240.0;

  PACE_TAU_RATE: Single = 0.50;
  PACE_TAU_SMOOTH: Single = 0.14;
  PACE_WINDOW: Single = 0.50;
  PACE_C_BASE: Single = 7.5;
  PACE_K_ENV: Single = 0.48;
  PACE_R_0: Single = 6.0;
  PACE_C_CAP: Single = 28.8;
  PACE_K_P_STREAM: Single = 4.8;
  PACE_K_P_TRAIL: Single = 3.2;
  PACE_K_P_LAND: Single = 60.0;
  PACE_LAND_RAMP: Single = 0.03;
  PACE_K_V: Single = 40.0;
  PACE_A_UP: Single = 5200.0;
  PACE_A_BRAKE: Single = 7200.0;
  PACE_J_UP: Single = 180000.0;
  PACE_J_BRAKE: Single = 320000.0;
  PACE_V_MAX: Single = 960.0;
  PACE_RESTART_AFTER: Single = 0.4;
  PACE_RESTART_DECAY: Single = 0.25;
  PACE_TRAIL: Single = 5.2;
  PACE_MIN: Single = 10.0;
  PACE_STEADY: Single = 3.0;
  PACE_LAND: Single = 18.0;
  PACE_LAND_MIN: Single = 8.0;
  PACE_MAX: Single = 40.0;
  PACE_ACCEL: Single = 5200.0;

type
  TPaceKind = (pkRest, pkClimbing);

  TPaceState = record
    Kind: TPaceKind;
    Ended: Single;
    Restart: Single;
    Active: Single;
    Superseded: Boolean;
  end;

  TStreamEdgePace = record
    MaskMax: Single;
    Floor: Single;
    Shrink: Single;
    CatchUp: Single;
    Duration: Single;
    Clip: Boolean;
    Overflow: Boolean;
    WordFade: Single;
    LineLag: Boolean;
    Trail: Single;
    Accel: Single;
  end;

  TGrowPaceTrack = record
    H: Single;
    V: Single;
    Target: Single;
    Age: Single;
    Mask: Single;
    Streaming: Boolean;
    Pace: TPaceState;
    RawRate: Single;
    Rate: Single;
    A: Single;
  end;

function StreamEdgePaceFeather: TStreamEdgePace;

function GrowPaceTrackSettled(H: Single): TGrowPaceTrack;
procedure GrowPaceTrackBeginStreaming(var T: TGrowPaceTrack);
procedure GrowPaceTrackClimb(var T: TGrowPaceTrack; Dt: Single; const Edge: TStreamEdgePace;
  RowSuperseded: Boolean);

function GrowPaceClimbSpeedAt(Rem, Rate: Single): Single;
function GrowPaceProbeSteadyClimbNoChatter: Boolean;
function GrowPaceProbeClimbNoopOnRest: Boolean;
function GrowPaceProbeStreamingStartsClimbing: Boolean;

implementation

function ClampF(Value, Lo, Hi: Single): Single;
begin
  if Value < Lo then Result := Lo
  else if Value > Hi then Result := Hi
  else Result := Value;
end;

function StreamEdgePaceFeather: TStreamEdgePace;
begin
  Result.MaskMax := 24.0;
  Result.Floor := 0.0;
  Result.Shrink := 300.0;
  Result.CatchUp := 1.0;
  Result.Duration := 1.0;
  Result.Clip := True;
  Result.Overflow := False;
  Result.WordFade := 0.10;
  Result.LineLag := True;
  Result.Trail := 0.0;
  Result.Accel := 0.0;
end;

function GrowPaceTrackSettled(H: Single): TGrowPaceTrack;
begin
  Result.H := H;
  Result.V := 0.0;
  Result.Target := H;
  Result.Age := 0.0;
  Result.Mask := 0.0;
  Result.Streaming := False;
  Result.Pace.Kind := pkRest;
  Result.RawRate := 0.0;
  Result.Rate := 0.0;
  Result.A := 0.0;
end;

procedure GrowPaceTrackBeginStreaming(var T: TGrowPaceTrack);
begin
  T.Streaming := True;
  if T.Pace.Kind = pkRest then
  begin
    T.Pace.Kind := pkClimbing;
    T.Pace.Ended := 0.0;
    if T.H <= 1e-4 then T.Pace.Restart := PACE_RESTART_DECAY else T.Pace.Restart := 0.0;
    T.Pace.Active := 0.0;
    T.Pace.Superseded := False;
  end
  else
    T.Pace.Superseded := False;
end;

procedure GrowPaceTrackClimb(var T: TGrowPaceTrack; Dt: Single; const Edge: TStreamEdgePace;
  RowSuperseded: Boolean);
var
  Ended, Restart, Active: Single;
  SupFlag: Boolean;
  Bias, UnbiasedRaw, Boost, Ramp, U, Lambda: Single;
  FullLineFeather: Boolean;
  EdgeTrail, EdgeAccel, MountBoost: Single;
  AUp, ABrake, JUp, JBrake, AStop, Beta, Rc, SEnv: Single;
  CBase, CCap, ShortCap, C0, CEff, VFf: Single;
  HZ, Rem, DStop, VParab, KApp, VStop: Single;
  ShortPull, KPMax, KFloor, IdlePull, CreepFloor, KStream: Single;
  VC, VStream, VLand, VTrack, VRef, ACmd: Single;
  VNext, NextH: Single;
  SupersededLocal: Boolean;
begin
  if T.Pace.Kind <> pkClimbing then Exit;

  Ended := T.Pace.Ended;
  Restart := T.Pace.Restart;
  Active := T.Pace.Active;
  SupFlag := T.Pace.Superseded;

  if T.Streaming then
    Active := Min(Active + Dt, 10.0);
  Bias := 1.0 - Exp(-(Active + 0.14) / PACE_TAU_RATE);
  T.RawRate := T.RawRate * Exp(-Dt / PACE_TAU_RATE);
  UnbiasedRaw := T.RawRate / Max(Bias, 0.24);
  T.Rate := T.Rate + (UnbiasedRaw - T.Rate) * (1.0 - Exp(-Dt / PACE_TAU_SMOOTH));

  if T.Streaming then Ended := 0.0 else Ended := Ended + Dt;
  Boost := ClampF(Restart / PACE_RESTART_DECAY, 0.0, 1.0);
  Restart := Max(Restart - Dt, 0.0);
  SupersededLocal := (not T.Streaming) and RowSuperseded;
  SupFlag := SupersededLocal;
  if SupersededLocal then Ramp := 0.016 else Ramp := PACE_LAND_RAMP;
  U := ClampF(Ended / Ramp, 0.0, 1.0);
  Lambda := U * U * (3.0 - 2.0 * U);

  FullLineFeather := (not Edge.LineLag) and Edge.Clip and (Edge.MaskMax > 0.0);
  if Edge.Trail > 0.0 then EdgeTrail := Edge.Trail
  else if FullLineFeather then EdgeTrail := ClampF(Edge.MaskMax * 0.75, 7.5, 24.0)
  else EdgeTrail := 0.0;
  if Edge.Accel > 0.0 then EdgeAccel := Edge.Accel
  else if FullLineFeather then EdgeAccel := 1100.0
  else EdgeAccel := 0.0;
  if T.H < 40.0 then MountBoost := Boost else MountBoost := 0.0;

  if (not SupersededLocal) and (EdgeAccel > 0.0) then
    AUp := EdgeAccel + Max(3200.0 - EdgeAccel, 0.0) * MountBoost
  else
    AUp := PACE_A_UP;
  if (not SupersededLocal) and (EdgeAccel > 0.0) then
    ABrake := Max(AUp * 1.6, 2200.0)
  else
    ABrake := PACE_A_BRAKE;
  if (not SupersededLocal) and (EdgeAccel > 0.0) then
    JUp := Min(AUp * 24.0, PACE_J_UP)
  else
    JUp := PACE_J_UP;
  if (not SupersededLocal) and (EdgeAccel > 0.0) then
    JBrake := Min(ABrake * 36.0, PACE_J_BRAKE)
  else
    JBrake := PACE_J_BRAKE;
  AStop := ABrake * 0.72;
  Beta := (AStop * AStop) / JBrake;
  Rc := Min(T.Rate, PACE_V_MAX);
  SEnv := (Rc * Rc) / (2.0 * AStop) + (Rc * AStop) / (2.0 * JBrake);

  if EdgeTrail > 0.0 then CBase := EdgeTrail else CBase := PACE_C_BASE;
  CCap := Max(PACE_C_CAP, CBase * 1.6);
  ShortCap := Max(T.Target - 16.0, T.Target * 0.25);
  C0 := Min(Min(CBase * (Rc / (Rc + PACE_R_0)) + PACE_K_ENV * SEnv, CCap), ShortCap);
  CEff := C0 * (1.0 - Lambda);
  VFf := Rc * (1.0 - Lambda);

  if T.A > 0.0 then
  begin
    HZ := T.H + T.V * (T.A / JBrake) +
      (T.A * T.A * T.A) / (6.0 * JBrake * JBrake);
  end
  else
    HZ := T.H;
  Rem := Max(T.Target - T.H, 0.0);
  DStop := Max(T.Target - HZ, 0.0);
  VParab := (Sqrt(Beta * Beta + 8.0 * AStop * DStop) - Beta) * 0.5;
  if SupersededLocal then KApp := 20.0
  else if EdgeAccel > 0.0 then KApp := 13.5
  else KApp := 16.0 + 24.0 * Lambda;
  if DStop < (2.0 * AStop / (KApp * KApp)) then
    VStop := Min(VParab, KApp * DStop + 0.5)
  else
    VStop := VParab;
  ShortPull := 1.0 - ClampF((T.Target - 22.0) / 18.0, 0.0, 1.0);
  if EdgeTrail > 0.0 then KPMax := PACE_K_P_TRAIL else KPMax := PACE_K_P_STREAM;
  KFloor := 2.0 + (KPMax - 2.0) * Max(Boost, ShortPull);
  IdlePull := 1.0 - ClampF(Rc / 18.0, 0.0, 1.0);
  CreepFloor := (1.45 + (KPMax - 1.45) * Boost) + 4.2 * IdlePull * IdlePull + 3.0 * ShortPull;
  KStream := ClampF(Rc / 5.0, KFloor, KPMax);
  VC := Max(VFf, CreepFloor * CEff);
  if Rem >= CEff then
    VStream := VC + KStream * (Rem - CEff)
  else if CEff > 1e-5 then
    VStream := VC * (Rem / CEff)
  else
    VStream := 0.0;
  if SupersededLocal then
    VLand := Max(26.0 * Rem, Max(Rc, T.V))
  else if EdgeAccel > 0.0 then
    VLand := Min(15.0 * Rem, Max(Max(Rc, T.V), 9.5 * Rem))
  else
    VLand := PACE_K_P_LAND * Rem;
  VTrack := VStream * (1.0 - Lambda) + VLand * Lambda;
  VRef := Min(Min(VTrack, VStop), PACE_V_MAX);

  ACmd := ClampF(PACE_K_V * (VRef - T.V), -ABrake, AUp);
  T.A := T.A + ClampF(ACmd - T.A, -JBrake * Dt, JUp * Dt);
  VNext := T.V + T.A * Dt;
  if VNext <= 0.0 then
  begin
    T.V := 0.0;
    T.A := 0.0;
  end
  else
    T.V := VNext;
  NextH := T.H + T.V * Dt;
  if NextH >= T.Target then
  begin
    T.H := T.Target;
    T.V := 0.0;
    T.A := 0.0;
  end
  else
    T.H := NextH;
  T.Age := T.Age + Dt;

  T.Pace.Ended := Ended;
  T.Pace.Restart := Restart;
  T.Pace.Active := Active;
  T.Pace.Superseded := SupFlag;
end;

procedure GrowPaceFrameSubsteps(var T: TGrowPaceTrack; Rem, Rate: Single; const Edge: TStreamEdgePace;
  FrameDt: Single);
var
  DtClamped, WholeF, Left, Dt: Single;
  Whole, K: Integer;
begin
  DtClamped := ClampF(FrameDt, 0.0, 1.0);
  WholeF := Floor(DtClamped / PACE_SUBSTEP + 1e-4);
  Whole := Trunc(WholeF);
  Left := DtClamped - Whole * PACE_SUBSTEP;
  if Left <= 1e-6 then Left := 0.0;
  for K := 1 to Whole do
  begin
    Dt := PACE_SUBSTEP;
    T.Rate := Rate;
    T.RawRate := Rate;
    T.H := 1000.0 - Rem;
    GrowPaceTrackClimb(T, Dt, Edge, False);
  end;
  if Left > 0.0 then
  begin
    T.Rate := Rate;
    T.RawRate := Rate;
    T.H := 1000.0 - Rem;
    GrowPaceTrackClimb(T, Left, Edge, False);
  end;
end;

function GrowPaceClimbSpeedAt(Rem, Rate: Single): Single;
var
  T: TGrowPaceTrack;
  Edge: TStreamEdgePace;
  N: Integer;
  FrameDt: Single;
begin
  T := GrowPaceTrackSettled(0.0);
  GrowPaceTrackBeginStreaming(T);
  T.Target := 1000.0;
  Edge := StreamEdgePaceFeather;
  FrameDt := 1.0 / 120.0;
  for N := 1 to 120 do
    GrowPaceFrameSubsteps(T, Rem, Rate, Edge, FrameDt);
  Result := T.V;
end;

function GrowPaceProbeSteadyClimbNoChatter: Boolean;
const
  Rates: array[0..3] of Single = (45.0, 60.0, 90.0, 100.0);
var
  R, Rem, Prev, V, Step: Single;
  I: Integer;
begin
  Step := 0.1;
  for I := 0 to High(Rates) do
  begin
    R := Rates[I];
    Rem := Step;
    Prev := GrowPaceClimbSpeedAt(Rem, R);
    while Rem < 40.0 do
    begin
      Rem := Rem + Step;
      V := GrowPaceClimbSpeedAt(Rem, R);
      if V < Prev - 0.3 then Exit(False);
      if V - Prev >= 3.0 then Exit(False);
      Prev := V;
    end;
    if not (Prev > R) then Exit(False);
  end;
  Result := True;
end;

function GrowPaceProbeClimbNoopOnRest: Boolean;
var
  T: TGrowPaceTrack;
  Edge: TStreamEdgePace;
  H0, V0: Single;
begin
  T := GrowPaceTrackSettled(12.0);
  H0 := T.H;
  V0 := T.V;
  Edge := StreamEdgePaceFeather;
  GrowPaceTrackClimb(T, PACE_SUBSTEP, Edge, False);
  Result := (Abs(T.H - H0) < 1e-6) and (Abs(T.V - V0) < 1e-6);
end;

function GrowPaceProbeStreamingStartsClimbing: Boolean;
var
  T: TGrowPaceTrack;
begin
  T := GrowPaceTrackSettled(0.0);
  GrowPaceTrackBeginStreaming(T);
  Result := (T.Pace.Kind = pkClimbing) and (T.Pace.Restart > 0.0);
end;

end.