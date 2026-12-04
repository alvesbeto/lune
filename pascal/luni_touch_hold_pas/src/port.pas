unit port;

{$mode objfpc}{$H+}

{ Pure hold timer helpers from crates/rune/src/runtime/input/touch.rs:
  sanitize_long_press, hold_duration, compensated_hold_due. }

interface

const
  LUNI_LONG_PRESS = 0.5;
  LUNI_HOST_HOLD_FALLBACK = 1.7;

  { Mirrors TouchHoldPolicy ordinals in upstream. }
  thpDirectTimer = 0;
  thpConfirmingTimer = 1;
  thpHostContextMenu = 2;

function SanitizeLongPress(Seconds: Double): Double;
{ Returns < 0 when unset (invalid); else positive seconds. }

function HoldDuration(Policy: Integer; LongPress: Double): Double;

function CompensatedHoldDue(Now, EventTime: Double; Policy: Integer;
  LongPress: Double; EventTimeFinite: Boolean): Double;

const
  lhsIdle = 0;
  lhsArmed = 1;
  lhsConfirming = 2;
  lhsFired = 3;

procedure HoldStepStart(var HoldState: Integer; var AttemptSeq: Integer;
  Now, EventTime: Double; Policy: Integer; LongPress: Double;
  EventTimeFinite: Boolean; out Due: Double);

function HoldStepTick(var HoldState: Integer; Due, Now: Double; Policy: Integer;
  Attempt: Integer): Boolean;

function HoldStepConfirm(var HoldState: Integer; Attempt, ExpectedAttempt: Integer): Boolean;

procedure HoldStepCancel(var HoldState: Integer);

function HoldStepHost(var HoldState: Integer): Boolean;

function HoldStartState(Now, EventTime: Double; Policy: Integer;
  LongPress: Double; EventTimeFinite: Boolean): Integer;

function HoldStartDue(Now, EventTime: Double; Policy: Integer;
  LongPress: Double; EventTimeFinite: Boolean): Double;

function HoldTickResult(State: Integer; Due, Now: Double; Policy, Attempt: Integer): Integer;
{ Packs new state and fire as state*10 + Ord(fire). }

function HoldCancelState(State: Integer): Integer;

function HoldConfirmResult(State, Attempt, Expected: Integer): Integer;
function HoldHostResult(State: Integer): Integer;

implementation

uses
  Math;

function SanitizeLongPress(Seconds: Double): Double;
begin
  if IsNan(Seconds) or IsInfinite(Seconds) or (Seconds <= 0.0) then
    Result := -1.0
  else
    Result := Seconds;
end;

function HoldDuration(Policy: Integer; LongPress: Double): Double;
var
  Base: Double;
  San: Double;
begin
  San := SanitizeLongPress(LongPress);
  if San < 0.0 then Base := LUNI_LONG_PRESS else Base := San;
  case Policy of
    thpHostContextMenu:
      if Base > LUNI_HOST_HOLD_FALLBACK then Result := Base
      else Result := LUNI_HOST_HOLD_FALLBACK;
  else
    Result := Base;
  end;
end;

function CompensatedHoldDue(Now, EventTime: Double; Policy: Integer;
  LongPress: Double; EventTimeFinite: Boolean): Double;
var
  Timeout, Delay: Double;
begin
  Timeout := HoldDuration(Policy, LongPress);
  if (Policy = thpDirectTimer) or not EventTimeFinite then
    Exit(Now + Timeout);
  Delay := Now - EventTime;
  if (Delay > 0.0) and (Delay < Timeout) then
    Result := Now + (Timeout - Delay)
  else
    Result := Now + Timeout;
end;

procedure HoldStepStart(var HoldState: Integer; var AttemptSeq: Integer;
  Now, EventTime: Double; Policy: Integer; LongPress: Double;
  EventTimeFinite: Boolean; out Due: Double);
begin
  Inc(AttemptSeq);
  Due := CompensatedHoldDue(Now, EventTime, Policy, LongPress, EventTimeFinite);
  HoldState := lhsArmed;
end;

function HoldStepTick(var HoldState: Integer; Due, Now: Double; Policy: Integer;
  Attempt: Integer): Boolean;
begin
  Result := False;
  if HoldState <> lhsArmed then Exit;
  if Now < Due then Exit;
  case Policy of
    thpDirectTimer:
      begin
        HoldState := lhsFired;
        Exit(True);
      end;
    thpConfirmingTimer, thpHostContextMenu:
      HoldState := lhsConfirming;
  end;
end;

function HoldStepConfirm(var HoldState: Integer; Attempt, ExpectedAttempt: Integer): Boolean;
begin
  Result := False;
  if HoldState <> lhsConfirming then Exit;
  if Attempt <> ExpectedAttempt then Exit;
  HoldState := lhsFired;
  Result := True;
end;

procedure HoldStepCancel(var HoldState: Integer);
begin
  HoldState := lhsIdle;
end;

function HoldStepHost(var HoldState: Integer): Boolean;
begin
  Result := False;
  case HoldState of
    lhsArmed, lhsConfirming:
      begin
        HoldState := lhsFired;
        Result := True;
      end;
  end;
end;

function HoldStartState(Now, EventTime: Double; Policy: Integer;
  LongPress: Double; EventTimeFinite: Boolean): Integer;
var
  Seq: Integer;
  Due: Double;
begin
  Result := lhsIdle;
  Seq := 0;
  HoldStepStart(Result, Seq, Now, EventTime, Policy, LongPress, EventTimeFinite, Due);
end;

function HoldStartDue(Now, EventTime: Double; Policy: Integer;
  LongPress: Double; EventTimeFinite: Boolean): Double;
var
  St, Seq: Integer;
begin
  St := lhsIdle;
  Seq := 0;
  HoldStepStart(St, Seq, Now, EventTime, Policy, LongPress, EventTimeFinite, Result);
end;

function HoldTickResult(State: Integer; Due, Now: Double; Policy, Attempt: Integer): Integer;
var
  Fire: Boolean;
  St: Integer;
begin
  St := State;
  Fire := HoldStepTick(St, Due, Now, Policy, Attempt);
  Result := St * 10 + Ord(Fire);
end;

function HoldCancelState(State: Integer): Integer;
begin
  Result := State;
  HoldStepCancel(Result);
end;

function HoldConfirmResult(State, Attempt, Expected: Integer): Integer;
var
  St: Integer;
  Fire: Boolean;
begin
  St := State;
  Fire := HoldStepConfirm(St, Attempt, Expected);
  Result := St * 10 + Ord(Fire);
end;

function HoldHostResult(State: Integer): Integer;
var
  St: Integer;
  Fire: Boolean;
begin
  St := State;
  Fire := HoldStepHost(St);
  Result := St * 10 + Ord(Fire);
end;

end.