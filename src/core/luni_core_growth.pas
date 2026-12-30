unit luni_core_growth;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/growth.rs — substeps, capped GrowTrack, and paced climb wiring. }

interface

uses
  SysUtils, Math, fpjson, luni_motion_spring, luni_core_growth_pace;

const
  GROWTH_SUBSTEP: Single = 1.0 / 240.0;
  GROWTH_SPRING_DURATION: Single = 0.32;

  CAP_START: Single = 1.875 * 60.0;
  CAP_RAMP_PER_S: Single = 28.2;
  CAP_MAX: Single = 11.5 * 60.0;
  CAP_MAX_LONG: Single = 16.0 * 60.0;
  CAP_LONG_DISTANCE: Single = 240.0;
  CAP_CARRYING_TAIL: Single = 7.5 * 60.0;
  CAP_NEAR: Single = 36.0;
  CAP_MASK_GROW: Single = 5.0 * 60.0;
  CAP_MAX_DECEL: Single = 1800.0;
  CAP_APPROACH: Single = 14.0;
  CAP_APPROACH_MIN: Single = 3.0;

  GROWTH_SETTLE: Single = 1.0 / 16.0;
  GROWTH_SETTLE_V: Single = 1.5;
  GROWTH_WHOLE_REACH: Single = 300.0;

type
  TStreamEdge = record
    MaskMax: Single;
    Floor: Single;
    Shrink: Single;
    CatchUp: Single;
    Duration: Single;
  end;

  TGrowTrack = record
    H: Single;
    V: Single;
    Target: Single;
    Age: Single;
    Mask: Single;
    Streaming: Boolean;
    Whole: Boolean;
    Duration: Single;
    Span: Single;
    Pace: TPaceState;
    RawRate: Single;
    Rate: Single;
    A: Single;
  end;

function StreamEdgeFeather: TStreamEdge;

function GrowthSubsteps(Dt: Single; out Whole: Cardinal; out Left: Single): Integer;
function GrowthSubstepsIterate(Dt: Single; out Steps: array of Single): Integer;

function GrowTrackSettled(Height: Single): TGrowTrack;
function GrowTrackPaced(const T: TGrowTrack): Boolean;
function GrowMoving(const T: TGrowTrack): Boolean;
procedure GrowTrackBeginStreaming(var T: TGrowTrack);
procedure GrowTrackSetKind(var T: TGrowTrack; Streaming, Whole: Boolean);
procedure GrowTrackRetarget(var T: TGrowTrack; NewTarget: Single);
procedure GrowTrackResetPace(var T: TGrowTrack);
function GrowTrackPrepareClose(var T: TGrowTrack; const FallbackSpring: TSpring; Hold: Boolean;
  Above: Single): Single;
procedure GrowTrackBrakeRewrap(var T: TGrowTrack; Dt: Single; const Spring: TSpring);
procedure GrowTrackStepBy(var T: TGrowTrack; FrameDt: Single; const GrowSpring: TSpring;
  const Edge: TStreamEdge; CarryingTail: Boolean; RowSuperseded: Boolean = False);
procedure GrowTrackStepSub(var T: TGrowTrack; const GrowSpring: TSpring; const Edge: TStreamEdge;
  CarryingTail: Boolean; RowSuperseded: Boolean = False);

function GrowthRunHeight(Fps, Distance: Single; Frame: Integer): Single;

function GrowthProbeSubsteps(Dt: Single): TJSONObject;
function GrowthProbeHeight(Fps, Distance: Single; Frame: Integer): Single;
function GrowthProbeCurveDelta(Dist, TimeSec: Single): Single;
function GrowthProbeStreamingClimbHeight: Single;
function GrowthProbeStreamingRawRate: Single;

implementation

function StreamEdgeFeather: TStreamEdge;
begin
  Result.MaskMax := 24.0;
  Result.Floor := 0.0;
  Result.Shrink := 300.0;
  Result.CatchUp := 1.0;
  Result.Duration := 1.0;
end;

function GrowStreamEdgeToPace(const Edge: TStreamEdge): TStreamEdgePace;
begin
  Result.MaskMax := Edge.MaskMax;
  Result.Floor := Edge.Floor;
  Result.Shrink := Edge.Shrink;
  Result.CatchUp := Edge.CatchUp;
  Result.Duration := Edge.Duration;
  Result.Clip := True;
  Result.Overflow := False;
  Result.WordFade := 0.10;
  Result.LineLag := True;
  Result.Trail := 0.0;
  Result.Accel := 0.0;
end;

function GrowTrackToPace(const T: TGrowTrack): TGrowPaceTrack;
begin
  Result.H := T.H;
  Result.V := T.V;
  Result.Target := T.Target;
  Result.Age := T.Age;
  Result.Mask := T.Mask;
  Result.Streaming := T.Streaming;
  Result.Pace := T.Pace;
  Result.RawRate := T.RawRate;
  Result.Rate := T.Rate;
  Result.A := T.A;
end;

procedure GrowTrackMergePace(var T: TGrowTrack; const P: TGrowPaceTrack);
begin
  T.H := P.H;
  T.V := P.V;
  T.Target := P.Target;
  T.Age := P.Age;
  T.Mask := P.Mask;
  T.Streaming := P.Streaming;
  T.Pace := P.Pace;
  T.RawRate := P.RawRate;
  T.Rate := P.Rate;
  T.A := P.A;
end;

function GrowthClampDt(Dt: Single): Single;
begin
  if IsNaN(Dt) or IsInfinite(Dt) then Result := 0.0
  else if Dt < 0.0 then Result := 0.0
  else if Dt > 1.0 then Result := 1.0
  else Result := Dt;
end;

function GrowthSubsteps(Dt: Single; out Whole: Cardinal; out Left: Single): Integer;
var
  Clamped: Single;
  W: Double;
begin
  Clamped := GrowthClampDt(Dt);
  W := Floor(Clamped / GROWTH_SUBSTEP + 1e-4);
  Whole := Trunc(W);
  Left := Clamped - Whole * GROWTH_SUBSTEP;
  if Left <= 1e-6 then Left := 0.0;
  Result := Whole;
  if Left > 0.0 then Inc(Result);
end;

function GrowthSubstepsIterate(Dt: Single; out Steps: array of Single): Integer;
var
  Whole: Cardinal;
  Left, Clamped: Single;
  I: Integer;
begin
  Clamped := GrowthClampDt(Dt);
  GrowthSubsteps(Clamped, Whole, Left);
  Result := 0;
  for I := 0 to Integer(Whole) - 1 do
  begin
    if Result > High(Steps) then Exit(Result);
    Steps[Result] := GROWTH_SUBSTEP;
    Inc(Result);
  end;
  if Left > 0.0 then
  begin
    if Result > High(Steps) then Exit;
    Steps[Result] := Left;
    Inc(Result);
  end;
end;

function GrowTrackPaced(const T: TGrowTrack): Boolean;
begin
  Result := T.Pace.Kind = pkClimbing;
end;

function GrowAtRest(const T: TGrowTrack; Remaining: Single): Boolean;
begin
  if GrowTrackPaced(T) then
  begin
    if T.Streaming then
      Result := (Abs(Remaining) <= GROWTH_SETTLE) and (Abs(T.V) <= GROWTH_SETTLE_V) and
        (Abs(T.A) <= 10.0)
    else
      Result := (Abs(Remaining) <= 1.0 / 32.0) and (Abs(T.V) <= 0.75) and (Abs(T.A) <= 25.0);
  end
  else
    Result := (Abs(Remaining) <= GROWTH_SETTLE) and (Abs(T.V) <= GROWTH_SETTLE_V);
end;

function GrowTrackSettled(Height: Single): TGrowTrack;
begin
  Result.H := Height;
  Result.V := 0.0;
  Result.Target := Height;
  Result.Age := 0.0;
  Result.Mask := 0.0;
  Result.Streaming := False;
  Result.Whole := False;
  Result.Duration := 0.0;
  Result.Span := 0.0;
  Result.Pace.Kind := pkRest;
  Result.RawRate := 0.0;
  Result.Rate := 0.0;
  Result.A := 0.0;
end;

function GrowMoving(const T: TGrowTrack): Boolean;
begin
  Result := not GrowAtRest(T, T.Target - T.H) or (T.Mask > 0.01);
end;

procedure GrowTrackBeginStreaming(var T: TGrowTrack);
var
  P: TGrowPaceTrack;
begin
  P := GrowTrackToPace(T);
  GrowPaceTrackBeginStreaming(P);
  GrowTrackMergePace(T, P);
end;

procedure GrowTrackSetKind(var T: TGrowTrack; Streaming, Whole: Boolean);
begin
  T.Streaming := Streaming;
  T.Whole := Whole;
  if Streaming then
    GrowTrackBeginStreaming(T)
  else if T.Pace.Kind = pkClimbing then
    T.Pace.Superseded := False;
end;

procedure GrowTrackRetarget(var T: TGrowTrack; NewTarget: Single);
var
  Moving, Restart: Boolean;
  DtH: Single;
begin
  if Abs(NewTarget - T.Target) <= 1e-4 then Exit;
  Moving := GrowMoving(T);
  Restart := T.Streaming and (not Moving) and (T.Age > PACE_RESTART_AFTER);
  if not Moving then
    T.Age := 0.0;
  if T.Streaming then
  begin
    DtH := Max(NewTarget - T.Target, 0.0);
    if DtH > 1e-4 then
    begin
      T.RawRate := T.RawRate + DtH / PACE_TAU_RATE;
      if (T.H <= 1e-4) and (T.Rate <= 1e-4) then
        T.Rate := Min(T.RawRate, 220.0);
    end;
    if Restart and (T.Pace.Kind = pkClimbing) then
    begin
      T.Pace.Restart := PACE_RESTART_DECAY;
      T.Pace.Active := 0.0;
    end;
  end;
  T.Target := NewTarget;
  T.Span := Abs(NewTarget - T.H);
end;

procedure GrowTrackResetPace(var T: TGrowTrack);
begin
  T.Pace.Kind := pkRest;
  T.Pace.Ended := 0.0;
  T.Pace.Restart := 0.0;
  T.Pace.Active := 0.0;
  T.Pace.Superseded := False;
  T.RawRate := 0.0;
  T.Rate := 0.0;
  T.A := 0.0;
end;

function GrowTrackPrepareClose(var T: TGrowTrack; const FallbackSpring: TSpring; Hold: Boolean;
  Above: Single): Single;
var
  Cut: Single;
begin
  T.Streaming := False;
  T.Whole := False;
  GrowTrackResetPace(T);
  if Hold then
    T.V := 0.0
  else if T.V > 0.0 then
    T.V := 0.0;
  Cut := 0.0;
  if (not IsInfinite(Above)) and (not IsNaN(Above)) and (Above > 0.0) and (T.H > 0.0) then
  begin
    Cut := Above;
    if Cut > T.H then Cut := T.H;
    if Cut < 0.0 then Cut := 0.0;
    T.H := T.H - Cut;
    if T.H < 0.0 then T.H := 0.0;
  end;
  T.Target := T.H;
  if Hold then
  begin
    T.Span := 0.0;
    T.Age := 0.0;
  end
  else
  begin
    GrowTrackRetarget(T, 0.0);
    if Cut > 0.0 then T.Mask := 0.0;
  end;
  if FallbackSpring.Duration > 0.0 then
    T.Duration := FallbackSpring.Duration;
  Result := Cut;
end;

procedure GrowTrackBrakeRewrap(var T: TGrowTrack; Dt: Single; const Spring: TSpring);
var
  Eff: TSpring;
  RemT, O, V, NextH: Single;
  Landed: Boolean;
  DAdj: Single;
begin
  if Dt <= 0.0 then Exit;
  RemT := T.Target - T.H;
  if (Spring.Bounce <= 0.0) or (Spring.Duration <= 1e-5) then
    Eff := Spring
  else
    Eff := SpringNew(Spring.Duration, 0.0);
  SpringSample(Eff, -RemT, T.V, 0.0, Dt, O, V);
  NextH := T.Target + O;
  Landed := NextH <= T.Target;
  if Landed then
  begin
    T.H := T.Target;
    T.V := 0.0;
    T.A := 0.0;
  end
  else
  begin
    T.H := NextH;
    T.V := V;
    DAdj := -T.A;
    if DAdj < -PACE_J_BRAKE * Dt then DAdj := -PACE_J_BRAKE * Dt;
    if DAdj > PACE_J_BRAKE * Dt then DAdj := PACE_J_BRAKE * Dt;
    T.A := T.A + DAdj;
  end;
  T.Age := T.Age + Dt;
end;

procedure GrowTrackStepBy(var T: TGrowTrack; FrameDt: Single; const GrowSpring: TSpring;
  const Edge: TStreamEdge; CarryingTail: Boolean; RowSuperseded: Boolean);
var
  Eff: TSpring;
  Dt, Aim, Rem: Single;
  X, V, Cap, Braking, Lim, D: Single;
  PrevH, Left, AimMask, Shrink, Dh: Single;
  Landed: Boolean;
  P: TGrowPaceTrack;
  EP: TStreamEdgePace;
  Paced: Boolean;
begin
  Dt := GrowthClampDt(FrameDt);
  if Dt > GROWTH_SUBSTEP then
    Dt := GROWTH_SUBSTEP;
  if Dt <= 0.0 then
    Exit;
  PrevH := T.H;
  Paced := GrowTrackPaced(T);
  Eff := SpringWithDuration(GrowSpring,
    Max(GrowSpring.Duration, T.Duration) * Max(Edge.Duration, 0.05));
  Aim := T.Target;
  Rem := Aim - T.H;
  if GrowAtRest(T, Rem) then
  begin
    if Paced then
      T.Age := T.Age + Dt;
    T.H := T.Target;
    T.V := 0.0;
    T.A := 0.0;
  end
  else if Paced and (Rem > 0.0) then
  begin
    P := GrowTrackToPace(T);
    EP := GrowStreamEdgeToPace(Edge);
    GrowPaceTrackClimb(P, Dt, EP, RowSuperseded);
    GrowTrackMergePace(T, P);
  end
  else if Paced and (Rem <= 0.0) then
    GrowTrackBrakeRewrap(T, Dt, Eff)
  else if T.Whole then
  begin
    Eff := SpringWithDuration(Eff, Eff.Duration * Max(Sqrt(T.Span / GROWTH_WHOLE_REACH), 1.0));
    SpringSample(Eff, T.H, T.V, T.Target, Dt, X, V);
    Landed := ((Rem >= 0.0) and (X >= T.Target)) or ((Rem <= 0.0) and (X <= T.Target));
    if Landed then
    begin
      T.H := T.Target;
      T.V := 0.0;
    end
    else
    begin
      T.H := X;
      T.V := V;
    end;
    T.Age := T.Age + Dt;
  end
  else
  begin
    SpringSample(Eff, T.H, T.V, T.Target, Dt, X, V);
    if Abs(Rem) > CAP_LONG_DISTANCE then Cap := CAP_MAX_LONG else Cap := CAP_MAX;
    if CarryingTail then Cap := Min(Cap, CAP_CARRYING_TAIL);
    Cap := Min(Cap, CAP_START * Exp(CAP_RAMP_PER_S * T.Age));
    if T.Streaming and (Rem > 0.0) and (Rem < CAP_NEAR) then
      Cap := Min(Cap, (0.085 * Rem + 0.65 * Min(Rem / 4.0, 1.0)) * 60.0 * Edge.CatchUp);
    Braking := Sqrt(2.0 * CAP_MAX_DECEL * Abs(Rem));
    Cap := Max(Cap, Min(Abs(T.V) - CAP_MAX_DECEL * Dt, Braking));
    Cap := Min(Cap, CAP_APPROACH * Abs(Rem) + CAP_APPROACH_MIN);
    D := X - T.H;
    Lim := Cap * Dt;
    if D > Lim then D := Lim
    else if D < -Lim then D := -Lim;
    Landed := ((Rem >= 0.0) and (D >= Rem)) or ((Rem <= 0.0) and (D <= Rem));
    if Landed then D := Rem;
    T.H := T.H + D;
    if Landed then T.V := 0.0 else T.V := D / Dt;
    T.Age := T.Age + Dt;
  end;

  Left := Max(0.0, T.Target - T.H);
  if T.Streaming or Paced then
  begin
    if Left > 1.0 / 32.0 then AimMask := Min(Edge.MaskMax, 2.0 * Left) else AimMask := 0.0;
  end
  else if Left > 0.25 then
    AimMask := Min(Edge.MaskMax, Max(Edge.Floor, 1.5 * Left))
  else
    AimMask := 0.0;

  if AimMask > T.Mask then
  begin
    if T.Streaming or Paced then
    begin
      Dh := Max(T.H - PrevH, 0.0);
      T.Mask := Min(T.Mask + Min(Dh, CAP_MASK_GROW * Dt), AimMask);
    end
    else
      T.Mask := Min(T.Mask + CAP_MASK_GROW * Dt, AimMask);
  end
  else
  begin
    if T.Streaming and (Left > 0.5) then Shrink := Edge.Shrink * 0.4 else Shrink := Edge.Shrink;
    T.Mask := Max(T.Mask - Shrink * Dt, AimMask);
  end;

  if T.Pace.Kind <> pkClimbing then
  begin
    T.RawRate := T.RawRate * Exp(-Dt / PACE_TAU_RATE);
    T.Rate := T.Rate + (T.RawRate - T.Rate) * (1.0 - Exp(-Dt / PACE_TAU_SMOOTH));
  end;

  if not GrowMoving(T) then
  begin
    T.H := T.Target;
    T.V := 0.0;
    T.A := 0.0;
    if not T.Streaming then
    begin
      T.Mask := 0.0;
      T.Pace.Kind := pkRest;
      T.Rate := 0.0;
      T.RawRate := 0.0;
    end;
  end;
end;

procedure GrowTrackStepSub(var T: TGrowTrack; const GrowSpring: TSpring; const Edge: TStreamEdge;
  CarryingTail: Boolean; RowSuperseded: Boolean);
begin
  GrowTrackStepBy(T, GROWTH_SUBSTEP, GrowSpring, Edge, CarryingTail, RowSuperseded);
end;

function GrowthRunHeight(Fps, Distance: Single; Frame: Integer): Single;
var
  T: TGrowTrack;
  Edge: TStreamEdge;
  Spring: TSpring;
  Acc, Dt: Single;
  K: Integer;
begin
  T := GrowTrackSettled(0.0);
  GrowTrackRetarget(T, Distance);
  Edge := StreamEdgeFeather;
  Spring := SpringNew(GROWTH_SPRING_DURATION, 0.0);
  Dt := 1.0 / Fps;
  Acc := 0.0;
  for K := 1 to Frame do
  begin
    Acc := Acc + Dt;
    while Acc >= GROWTH_SUBSTEP - 1e-6 do
    begin
      GrowTrackStepSub(T, Spring, Edge, False);
      Acc := Acc - GROWTH_SUBSTEP;
    end;
  end;
  Result := T.H;
end;

function GrowthProbeSubsteps(Dt: Single): TJSONObject;
var
  Whole: Cardinal;
  Left, Clamped, Sum: Single;
  N: Integer;
  Steps: array[0..255] of Single;
begin
  Clamped := GrowthClampDt(Dt);
  N := GrowthSubstepsIterate(Clamped, Steps);
  GrowthSubsteps(Clamped, Whole, Left);
  Sum := Clamped;
  Result := TJSONObject.Create;
  Result.Add('n', N);
  Result.Add('sum', Sum);
end;

function GrowthProbeHeight(Fps, Distance: Single; Frame: Integer): Single;
begin
  Result := GrowthRunHeight(Fps, Distance, Frame);
end;

function GrowthProbeCurveDelta(Dist, TimeSec: Single): Single;
var
  H30, H120: Single;
  Fps30, Fps120: Single;
  Frame30, Frame120: Integer;
begin
  Fps30 := 30.0;
  Fps120 := 120.0;
  Frame30 := Round(TimeSec * Fps30);
  if Frame30 < 1 then Frame30 := 1;
  Frame120 := Round(TimeSec * Fps120);
  if Frame120 < 1 then Frame120 := 1;
  H30 := GrowthRunHeight(Fps30, Dist, Frame30);
  H120 := GrowthRunHeight(Fps120, Dist, Frame120);
  Result := Abs(H30 - H120);
end;

function GrowthProbeStreamingClimbHeight: Single;
var
  T: TGrowTrack;
  Edge: TStreamEdge;
  Spring: TSpring;
  K: Integer;
begin
  T := GrowTrackSettled(0.0);
  GrowTrackBeginStreaming(T);
  GrowTrackRetarget(T, 120.0);
  Edge := StreamEdgeFeather;
  Spring := SpringNew(GROWTH_SPRING_DURATION, 0.0);
  for K := 1 to 480 do
    GrowTrackStepSub(T, Spring, Edge, False);
  Result := T.H;
end;

function GrowthProbeStreamingRawRate: Single;
var
  T: TGrowTrack;
begin
  T := GrowTrackSettled(0.0);
  GrowTrackBeginStreaming(T);
  GrowTrackRetarget(T, 48.0);
  Result := T.RawRate;
end;

end.