unit walk_dev;

{$mode objfpc}{$H+}

{ Legacy Dev reference transcribed from crates/rune-core/src/growth/walk.rs. }

interface

uses
  SysUtils, Math, motion_spring;

const
  DEV_SUBSTEP: Single = 1.0 / 240.0;
  DEV_FOLD_FEATHER_GROW: Single = 600.0;
  DEV_WHOLE_REACH: Single = 300.0;
  DEV_SETTLE: Single = 1.0 / 16.0;
  DEV_SETTLE_V: Single = 1.5;

  DEVP_WINDOW: Single = 0.5;
  DEVP_TRAIL: Single = 5.2;
  DEVP_MIN: Single = 10.0;
  DEVP_STEADY: Single = 3.0;
  DEVP_RESTART_AFTER: Single = 0.4;
  DEVP_RESTART_DECAY: Single = 0.25;
  DEVP_LAND: Single = 18.0;
  DEVP_LAND_RAMP: Single = 0.15;
  DEVP_LAND_MIN: Single = 8.0;
  DEVP_MAX: Single = 40.0;
  DEVP_ACCEL: Single = 6000.0;

  DEVC_START: Single = 1.875 * 60.0;
  DEVC_RAMP_PER_S: Single = 28.2;
  DEVC_MAX: Single = 11.5 * 60.0;
  DEVC_MAX_LONG: Single = 16.0 * 60.0;
  DEVC_LONG_DISTANCE: Single = 240.0;
  DEVC_CARRYING_TAIL: Single = 7.5 * 60.0;
  DEVC_NEAR: Single = 36.0;
  DEVC_MASK_GROW: Single = 5.0 * 60.0;
  DEVC_MAX_DECEL: Single = 1800.0;
  DEVC_APPROACH: Single = 14.0;
  DEVC_APPROACH_MIN: Single = 3.0;

type
  TWalkDev = record
    H: Single;
    V: Single;
    Target: Single;
    Age: Single;
    Mask: Single;
    Streaming: Boolean;
    Whole: Boolean;
    Duration: Single;
    Span: Single;
    Paced: Boolean;
    Rate: Single;
    Ended: Single;
    Restart: Single;
    Shut: Boolean;
    Riding: Boolean;
    HasSlide: Boolean;
    SlideA: Single;
    SlideB: Single;
    Restore: Single;
    HasGive: Boolean;
    Give: Single;
    HasStage: Boolean;
    Stage: Single;
    HasGlide: Boolean;
    GlideSpring: TSpring;
  end;

  TDevEdge = record
    MaskMax: Single;
    Floor: Single;
    Shrink: Single;
    CatchUp: Single;
    Duration: Single;
  end;

function WalkDevSettled(H: Single): TWalkDev;
procedure WalkDevSetKind(var D: TWalkDev; Streaming, Whole: Boolean);
procedure WalkDevRetarget(var D: TWalkDev; Target: Single);
procedure WalkDevStep(var D: TWalkDev; const Edge: TDevEdge; const Spring: TSpring; CarryingTail: Boolean);

function WalkDevMoving(const D: TWalkDev): Boolean;
function WalkDevLift(const D: TWalkDev): Single;

implementation

function ClampF(Value, Lo, Hi: Single): Single;
begin
  if Value < Lo then Result := Lo
  else if Value > Hi then Result := Hi
  else Result := Value;
end;

function WalkDevLift(const D: TWalkDev): Single;
begin
  if not D.HasSlide then Result := 0.0
  else Result := Max(D.SlideA + D.SlideB * D.H, 0.0);
end;

function WalkDevAtRest(const D: TWalkDev; Remaining: Single): Boolean;
var
  Dist, Spd: Single;
begin
  if (D.Duration > 0.0) or (D.Target = 0.0) then
  begin
    Dist := 1.0 / 128.0;
    Spd := 0.5;
  end
  else
  begin
    Dist := DEV_SETTLE;
    Spd := DEV_SETTLE_V;
  end;
  Result := (Abs(Remaining) <= Dist) and (Abs(D.V) <= Spd);
end;

function WalkDevMoving(const D: TWalkDev): Boolean;
begin
  Result := not WalkDevAtRest(D, D.Target - D.H) or (D.Mask > 0.01);
end;

function WalkDevSettled(H: Single): TWalkDev;
begin
  Result.H := H;
  Result.V := 0.0;
  Result.Target := H;
  Result.Age := 0.0;
  Result.Mask := 0.0;
  Result.Streaming := False;
  Result.Whole := False;
  Result.Duration := 0.0;
  Result.Span := 0.0;
  Result.Paced := False;
  Result.Rate := 0.0;
  Result.Ended := 0.0;
  Result.Restart := 0.0;
  Result.Shut := False;
  Result.Riding := False;
  Result.HasSlide := False;
  Result.Restore := 0.0;
  Result.HasGive := False;
  Result.HasStage := False;
  Result.HasGlide := False;
end;

procedure WalkDevSetKind(var D: TWalkDev; Streaming, Whole: Boolean);
begin
  D.Streaming := Streaming;
  if Streaming and (not D.Paced) then
    D.Restart := 0.0;
  D.Paced := D.Paced or Streaming;
  D.Whole := Whole;
  if not Streaming then
  begin
    D.HasStage := False;
    D.Shut := False;
    D.HasGlide := False;
  end;
end;

procedure WalkDevRetarget(var D: TWalkDev; Target: Single);
var
  Lift, Dlt: Single;
  Restart: Boolean;
begin
  if Abs(Target - D.Target) <= 1e-4 then Exit;
  Lift := WalkDevLift(D);
  Restart := D.Streaming and (not WalkDevMoving(D)) and (D.Age > DEVP_RESTART_AFTER);
  if not WalkDevMoving(D) then
    D.Age := 0.0;
  if D.Streaming then
  begin
    D.Rate := D.Rate + Max(Target - D.Target, 0.0) / DEVP_WINDOW;
    if Restart then
      D.Restart := DEVP_RESTART_DECAY;
  end;
  D.Target := Target;
  D.Span := Abs(Target - D.H);
  D.HasStage := False;
  D.HasGive := False;
  D.Shut := D.HasGlide and (Target < D.H);
  Dlt := Target - D.H;
  if (Lift > 1.0 / 64.0) and (Abs(Dlt) > 1.0 / 64.0) then
  begin
    D.HasSlide := True;
    D.SlideA := Lift * Target / Dlt;
    D.SlideB := -Lift / Dlt;
  end
  else
    D.HasSlide := False;
  D.Riding := False;
end;

procedure WalkDevClimb(var D: TWalkDev; Rem: Single; CarryingTail: Boolean);
var
  Dt, Landing, Boost, FloorW, W, A, Cap, V: Single;
begin
  Dt := DEV_SUBSTEP;
  if D.Streaming then D.Ended := 0.0 else D.Ended := D.Ended + Dt;
  Landing := Min(D.Ended / DEVP_LAND_RAMP, 1.0);
  Boost := ClampF(D.Restart / DEVP_RESTART_DECAY, 0.0, 1.0);
  FloorW := DEVP_STEADY + (DEVP_MIN - DEVP_STEADY) * Boost;
  D.Restart := Max(D.Restart - Dt, 0.0);
  W := ClampF(D.Rate / DEVP_TRAIL, FloorW + (DEVP_LAND - FloorW) * Landing, DEVP_MAX);
  A := ClampF(W * W * Rem - 2.0 * W * D.V, -DEVP_ACCEL, DEVP_ACCEL);
  if Abs(Rem) > DEVC_LONG_DISTANCE then Cap := DEVC_MAX_LONG else Cap := DEVC_MAX;
  if CarryingTail then Cap := Min(Cap, DEVC_CARRYING_TAIL);
  V := Max(D.V + A * Dt, DEVP_LAND_MIN * Landing);
  V := Min(V, Min(Cap, Sqrt(2.0 * DEVP_ACCEL * Rem)));
  if V * Dt >= Rem then
  begin
    D.H := D.Target;
    D.V := 0.0;
  end
  else
  begin
    D.H := D.H + V * Dt;
    D.V := V;
  end;
  D.Age := D.Age + Dt;
end;

procedure WalkDevStep(var D: TWalkDev; const Edge: TDevEdge; const Spring: TSpring; CarryingTail: Boolean);
var
  PrevH, Dt, Aim, Rem, Left, AimMask, Dh: Single;
  Eff, Own: TSpring;
  X, V, Cap, Braking, Lim, Dv: Single;
  Landed: Boolean;
begin
  PrevH := D.H;
  Dt := DEV_SUBSTEP;
  Eff := SpringWithDuration(Spring, Max(Spring.Duration, D.Duration) * Max(Edge.Duration, 0.05));
  if D.HasStage then Aim := D.Stage else Aim := D.Target;
  Rem := Aim - D.H;
  if D.HasStage and (Abs(Rem) < 1.0) then
  begin
    D.Restore := D.Restore + WalkDevLift(D);
    D.HasSlide := False;
    D.Riding := False;
    D.H := D.Target;
    D.V := 0.0;
    D.HasStage := False;
  end
  else if WalkDevAtRest(D, Rem) then
  begin
    D.H := D.Target;
    D.V := 0.0;
    if D.Paced then D.Age := D.Age + Dt;
  end
  else if D.Paced and (Rem > 0.0) then
    WalkDevClimb(D, Rem, CarryingTail)
  else if D.HasGlide and (not D.Streaming) then
  begin
    Own := D.GlideSpring;
    SpringSample(Own, D.H, D.V, Aim, Dt, X, V);
    Landed := ((Rem >= 0.0) and (X >= Aim)) or ((Rem <= 0.0) and (X <= Aim));
    if Landed then
    begin
      D.H := Aim;
      D.V := 0.0;
    end
    else
    begin
      D.H := X;
      D.V := V;
    end;
    D.Age := D.Age + Dt;
  end
  else if D.Whole then
  begin
    Eff := SpringWithDuration(Eff, Eff.Duration * Max(Sqrt(D.Span / DEV_WHOLE_REACH), 1.0));
    SpringSample(Eff, D.H, D.V, D.Target, Dt, X, V);
    Landed := ((Rem >= 0.0) and (X >= D.Target)) or ((Rem <= 0.0) and (X <= D.Target));
    if Landed then
    begin
      D.H := D.Target;
      D.V := 0.0;
    end
    else
    begin
      D.H := X;
      D.V := V;
    end;
    D.Age := D.Age + Dt;
  end
  else
  begin
    SpringSample(Eff, D.H, D.V, D.Target, Dt, X, V);
    if Abs(Rem) > DEVC_LONG_DISTANCE then Cap := DEVC_MAX_LONG else Cap := DEVC_MAX;
    if CarryingTail then Cap := Min(Cap, DEVC_CARRYING_TAIL);
    Cap := Min(Cap, DEVC_START * Exp(DEVC_RAMP_PER_S * D.Age));
    if D.Streaming and (Rem > 0.0) and (Rem < DEVC_NEAR) then
      Cap := Min(Cap, (0.085 * Rem + 0.65 * Min(Rem / 4.0, 1.0)) * 60.0 * Edge.CatchUp);
    Braking := Sqrt(2.0 * DEVC_MAX_DECEL * Abs(Rem));
    Cap := Max(Cap, Min(Abs(D.V) - DEVC_MAX_DECEL * Dt, Braking));
    Cap := Min(Cap, DEVC_APPROACH * Abs(Rem) + DEVC_APPROACH_MIN);
    Dv := X - D.H;
    Lim := Cap * Dt;
    if Dv > Lim then Dv := Lim else if Dv < -Lim then Dv := -Lim;
    Landed := ((Rem >= 0.0) and (Dv >= Rem)) or ((Rem <= 0.0) and (Dv <= Rem));
    if Landed then Dv := Rem;
    D.H := D.H + Dv;
    if Landed then D.V := 0.0 else D.V := Dv / Dt;
    D.Age := D.Age + Dt;
  end;

  Left := Max(0.0, D.Target - D.H);
  if Left > 0.25 then
  begin
    if D.Streaming or D.Paced then
      AimMask := Min(Edge.MaskMax, Max(Edge.Floor, Min(Left * 2.0, Left * 2.5)))
    else
      AimMask := Min(Edge.MaskMax, Max(Edge.Floor, 1.5 * Left));
  end
  else
    AimMask := 0.0;

  if AimMask > D.Mask then
  begin
    if D.Streaming or D.Paced then
    begin
      Dh := Max(D.H - PrevH, 0.0);
      D.Mask := Min(D.Mask + Min(Dh, DEVC_MASK_GROW * Dt), AimMask);
    end
    else
      D.Mask := Min(D.Mask + DEVC_MASK_GROW * Dt, AimMask);
  end
  else
    D.Mask := Max(D.Mask - Edge.Shrink * Dt, AimMask);

  D.Rate := D.Rate * Exp(-Dt / DEVP_WINDOW);

  if not WalkDevMoving(D) then
  begin
    if not D.Shut then
    begin
      D.HasSlide := False;
      D.Riding := False;
    end;
    if not D.Streaming then
    begin
      D.Paced := False;
      D.Rate := 0.0;
      D.Ended := 0.0;
    end;
  end;
end;

end.