unit luni_autoscroll;

{$mode objfpc}{$H+}

{ Middle-click autoscroll state machine from crates/rune/src/runtime/input/autoscroll.rs.
  A press that ends autoscroll still notifies passive OnAnyPress observers (rune #13796). }

interface

const
  LUNI_AUTOSCROLL_RADIUS = 15.0;
  LUNI_AUTOSCROLL_RATE = 0.04;
  LUNI_AUTOSCROLL_EXPONENT = 2.2;
  LUNI_AUTOSCROLL_MAX_STEP = 0.05;
{$IFDEF DARWIN}
  LUNI_AUTOSCROLL_ENABLED = False;
{$ELSE}
  LUNI_AUTOSCROLL_ENABLED = True;
{$ENDIF}

  astIdle = 0;
  astActive = 1;
  astSwallowing = 2;

  aseDown = 0;
  aseMoved = 1;
  aseDue = 2;
  aseStuck = 3;
  aseRoom = 4;
  asePress = 5;
  aseRelease = 6;
  aseKey = 7;
  aseCancel = 8;

  aefWake = 1;
  aefScroll = 2;

  { Mirrors input/cursor.rs `pan` ordinals for bridge + runtime cursor pick. }
  apckNorth = 1;
  apckSouth = 2;
  apckEast = 3;
  apckWest = 4;
  apckNorthEast = 5;
  apckNorthWest = 6;
  apckSouthEast = 7;
  apckSouthWest = 8;
  apckMiddle = 9;
  apckMiddleHorizontal = 10;
  apckMiddleVertical = 11;

type
  TAutoscrollViewports = record
    HNode: Integer;
    VNode: Integer;
  end;

  TAutoscrollState = record
    Tag: Integer;
    Views: TAutoscrollViewports;
    OriginX, OriginY: Single;
    AtX, AtY: Single;
    Held: Boolean;
    Away: Boolean;
    Last: Double;
    Attempt: Integer;
    SwallowButton: Integer;
  end;

  TAutoscrollEvent = record
    Kind: Integer;
    Now: Double;
    AtX, AtY: Single;
    OriginX, OriginY: Single;
    Views: TAutoscrollViewports;
    Attempt: Integer;
    Button: Integer;
  end;

  TAutoscrollStepResult = record
    Took: Boolean;
    EffectMask: Integer;
    WakeAt: Double;
    ScrollByX, ScrollByY: Double;
  end;

function AutoscrollDefaultState: TAutoscrollState;
function AutoscrollSpeed(D: Single): Single;
function AutoscrollVelocity(const Views: TAutoscrollViewports;
  OriginX, OriginY, AtX, AtY: Single; out Vx, Vy: Single): Boolean;
function AutoscrollIsActive(const St: TAutoscrollState): Boolean;
function AutoscrollAttemptArmed(const St: TAutoscrollState): Boolean;

function AutoscrollStep(var Seq: Integer; var St: TAutoscrollState;
  const Ev: TAutoscrollEvent): TAutoscrollStepResult;

function AutoscrollRoomRearmsScenario: Integer;
function AutoscrollPanCursorKind(HasH, HasV: Boolean; Vx, Vy: Single): Integer;

implementation

uses
  Math;

function SignNonZero(V: Single): Single;
begin
  if V > 0.0 then Result := 1.0
  else if V < 0.0 then Result := -1.0
  else Result := 0.0;
end;

function AutoscrollDefaultState: TAutoscrollState;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Attempt := -1;
end;

function AutoscrollSpeed(D: Single): Single;
var
  Ad: Single;
begin
  Ad := Abs(D);
  if Ad <= LUNI_AUTOSCROLL_RADIUS then Exit(0.0);
  Result := LUNI_AUTOSCROLL_RATE * Power(Ad, LUNI_AUTOSCROLL_EXPONENT) * SignNonZero(D);
end;

function AxisVelocity(HasView: Boolean; D: Single): Single;
begin
  if HasView then Result := AutoscrollSpeed(D) else Result := 0.0;
end;

function AutoscrollVelocity(const Views: TAutoscrollViewports;
  OriginX, OriginY, AtX, AtY: Single; out Vx, Vy: Single): Boolean;
begin
  Vx := AxisVelocity(Views.HNode <> 0, AtX - OriginX);
  Vy := AxisVelocity(Views.VNode <> 0, AtY - OriginY);
  Result := (Vx <> 0.0) or (Vy <> 0.0);
end;

function AutoscrollIsActive(const St: TAutoscrollState): Boolean;
begin
  Result := St.Tag = astActive;
end;

function AutoscrollAttemptArmed(const St: TAutoscrollState): Boolean;
begin
  Result := (St.Tag = astActive) and (St.Attempt >= 0);
end;

function AutoscrollStep(var Seq: Integer; var St: TAutoscrollState;
  const Ev: TAutoscrollEvent): TAutoscrollStepResult;
var
  Vx, Vy: Single;
  Moving: Boolean;
  Dt: Double;
begin
  Result.Took := False;
  Result.EffectMask := 0;
  Result.WakeAt := 0.0;
  Result.ScrollByX := 0.0;
  Result.ScrollByY := 0.0;

  case Ev.Kind of
    aseDown:
      if St.Tag = astIdle then
      begin
        St.Tag := astActive;
        St.Views := Ev.Views;
        St.OriginX := Ev.OriginX;
        St.OriginY := Ev.OriginY;
        St.AtX := Ev.OriginX;
        St.AtY := Ev.OriginY;
        St.Held := True;
        St.Away := False;
        St.Last := Ev.Now;
        St.Attempt := -1;
        Result.Took := True;
      end;
    aseMoved:
      if St.Tag = astActive then
      begin
        Moving := AutoscrollVelocity(St.Views, St.OriginX, St.OriginY, Ev.AtX, Ev.AtY, Vx, Vy);
        if not Moving then
          St.Attempt := -1
        else if St.Attempt < 0 then
        begin
          St.Attempt := Seq;
          Inc(Seq);
          St.Last := Ev.Now;
          Result.EffectMask := aefWake;
          Result.WakeAt := Ev.Now;
        end;
        St.AtX := Ev.AtX;
        St.AtY := Ev.AtY;
        if Moving then St.Away := True;
      end;
    aseDue:
      if (St.Tag = astActive) and (St.Attempt >= 0) and (St.Attempt = Ev.Attempt) then
      begin
        AutoscrollVelocity(St.Views, St.OriginX, St.OriginY, St.AtX, St.AtY, Vx, Vy);
        Dt := Ev.Now - St.Last;
        if Dt < 0.0 then Dt := 0.0
        else if Dt > LUNI_AUTOSCROLL_MAX_STEP then Dt := LUNI_AUTOSCROLL_MAX_STEP;
        St.Last := Ev.Now;
        St.Attempt := Seq;
        Inc(Seq);
        Result.ScrollByX := Vx * Dt;
        Result.ScrollByY := Vy * Dt;
        Result.EffectMask := aefScroll or aefWake;
        Result.WakeAt := Ev.Now;
      end;
    aseStuck:
      if St.Tag = astActive then
        St.Attempt := -1;
    aseRoom:
      if (St.Tag = astActive) and (St.Attempt < 0) and
         AutoscrollVelocity(St.Views, St.OriginX, St.OriginY, St.AtX, St.AtY, Vx, Vy) then
      begin
        St.Last := Ev.Now;
        St.Attempt := Seq;
        Inc(Seq);
        Result.EffectMask := aefWake;
        Result.WakeAt := Ev.Now;
      end;
    aseRelease:
      if (Ev.Button = 2) and (St.Tag = astActive) and St.Held then
      begin
        if St.Away then
          St := AutoscrollDefaultState
        else
        begin
          St.Held := False;
          St.Attempt := -1;
        end;
        Result.Took := True;
      end
      else if (St.Tag = astSwallowing) and (Ev.Button = St.SwallowButton) then
      begin
        St := AutoscrollDefaultState;
        Result.Took := True;
      end;
    asePress:
      if St.Tag = astActive then
      begin
        St.Tag := astSwallowing;
        St.SwallowButton := Ev.Button;
        Result.Took := True;
      end;
    aseKey:
      if St.Tag = astActive then
      begin
        St := AutoscrollDefaultState;
        Result.Took := True;
      end;
    aseCancel:
      St := AutoscrollDefaultState;
  end;
end;

function AutoscrollRoomRearmsScenario: Integer;
var
  Seq: Integer;
  St: TAutoscrollState;
  Ev: TAutoscrollEvent;
  R: TAutoscrollStepResult;
  Views: TAutoscrollViewports;
  FirstAttempt: Integer;
begin
  Seq := 0;
  St := AutoscrollDefaultState;
  Views.HNode := 0;
  Views.VNode := 1;

  Ev.Kind := aseRoom;
  Ev.Now := 1.0;
  R := AutoscrollStep(Seq, St, Ev);
  if R.Took or (R.EffectMask <> 0) or (St.Tag <> astIdle) then Exit(0);

  Ev.Kind := aseDown;
  Ev.Views := Views;
  Ev.OriginX := 100.0;
  Ev.OriginY := 100.0;
  Ev.Now := 1.0;
  R := AutoscrollStep(Seq, St, Ev);
  if not R.Took or (St.Tag <> astActive) or (St.Attempt >= 0) then Exit(0);

  Ev.Kind := aseRoom;
  Ev.Now := 2.0;
  R := AutoscrollStep(Seq, St, Ev);
  if R.EffectMask <> 0 then Exit(0);

  Ev.Kind := aseMoved;
  Ev.AtX := 100.0;
  Ev.AtY := 20.0;
  Ev.Now := 2.0;
  R := AutoscrollStep(Seq, St, Ev);
  if (R.EffectMask and aefWake) = 0 then Exit(0);
  if Abs(R.WakeAt - 2.0) > 1e-6 then Exit(0);
  if (St.Tag <> astActive) or (St.Attempt < 0) then Exit(0);
  FirstAttempt := St.Attempt;

  Ev.Kind := aseRoom;
  Ev.Now := 2.5;
  R := AutoscrollStep(Seq, St, Ev);
  if R.EffectMask <> 0 then Exit(0);
  if St.Attempt <> FirstAttempt then Exit(0);

  Ev.Kind := aseStuck;
  R := AutoscrollStep(Seq, St, Ev);
  if (St.Tag <> astActive) or (St.Attempt >= 0) or (Abs(St.Last - 2.0) > 1e-6) then Exit(0);

  Ev.Kind := aseRoom;
  Ev.Now := 7.0;
  R := AutoscrollStep(Seq, St, Ev);
  if (R.EffectMask and aefWake) = 0 then Exit(0);
  if Abs(R.WakeAt - 7.0) > 1e-6 then Exit(0);
  if (St.Attempt < 0) or (St.Attempt = FirstAttempt) or (Abs(St.Last - 7.0) > 1e-6) then Exit(0);

  Ev.Kind := aseMoved;
  Ev.AtX := 100.0;
  Ev.AtY := 105.0;
  Ev.Now := 7.5;
  R := AutoscrollStep(Seq, St, Ev);
  if R.EffectMask <> 0 then Exit(0);
  if St.Attempt >= 0 then Exit(0);

  Ev.Kind := aseRoom;
  Ev.Now := 8.0;
  R := AutoscrollStep(Seq, St, Ev);
  if R.EffectMask <> 0 then Exit(0);
  if St.Attempt >= 0 then Exit(0);

  Result := 1;
end;

function AutoscrollPanCursorKind(HasH, HasV: Boolean; Vx, Vy: Single): Integer;
var
  East, West, North, South: Boolean;
begin
  East := Vx > 0.0;
  West := Vx < 0.0;
  South := Vy > 0.0;
  North := Vy < 0.0;
  if North then
  begin
    if East then Exit(apckNorthEast);
    if West then Exit(apckNorthWest);
    Exit(apckNorth);
  end;
  if South then
  begin
    if East then Exit(apckSouthEast);
    if West then Exit(apckSouthWest);
    Exit(apckSouth);
  end;
  if East then Exit(apckEast);
  if West then Exit(apckWest);
  if HasH and (not HasV) then Exit(apckMiddleHorizontal);
  if HasV and (not HasH) then Exit(apckMiddleVertical);
  Result := apckMiddle;
end;

end.