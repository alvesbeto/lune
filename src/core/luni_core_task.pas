unit luni_core_task;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/task.rs — per-thread idle tidy schedule (Tidy). }

interface

uses
  SysUtils, Math;

const
  TASK_IDLE_SEC = 10.0;
  TASK_IDLE_MIN_GAP_SEC = 180.0;

type
  TTaskTidyKind = (ttkIdle, ttkPending);

  TTaskTidy = record
    Kind: TTaskTidyKind;
    HasLast: Boolean;
    LastSec: Double;
    DueSec: Double;
  end;

function TaskTidyNew: TTaskTidy;
function TaskTidyOnWorkWith(const T: TTaskTidy; NowSec, IdleSec, MinGapSec: Double): TTaskTidy;
function TaskTidyOnWork(const T: TTaskTidy; NowSec: Double): TTaskTidy;
function TaskTidyWait(const T: TTaskTidy; NowSec: Double; HasHook: Boolean): Double;
function TaskTidyTakeDue(var T: TTaskTidy; NowSec: Double; HasHook: Boolean): Boolean;
function TaskTidyTakeOnExit(var T: TTaskTidy; HasHook: Boolean): Boolean;

function TaskProbeTidyWaitFresh: Double;
function TaskProbeTidyTakeDueFresh: Integer;
function TaskProbeTidyWaitAfterWork: Double;
function TaskProbeTidyTakeDueAt9s: Integer;
function TaskProbeTidyTakeDueAt10s: Integer;
function TaskProbeTidyWaitSecondWork: Double;
function TaskProbeTidyTakeDueBeforeGap: Integer;
function TaskProbeTidyTakeOnExitPending: Integer;
function TaskProbeIdleSec: Double;
function TaskProbeIdleMinGapSec: Double;

implementation

function TaskTidyNew: TTaskTidy;
begin
  Result.Kind := ttkIdle;
  Result.HasLast := False;
  Result.LastSec := 0.0;
  Result.DueSec := 0.0;
end;

function TaskTidyOnWorkWith(const T: TTaskTidy; NowSec, IdleSec, MinGapSec: Double): TTaskTidy;
var
  LastSec: Double;
  HasLast: Boolean;
  Due: Double;
begin
  HasLast := T.HasLast;
  LastSec := T.LastSec;
  if HasLast then
    Due := Max(LastSec + MinGapSec, NowSec + IdleSec)
  else
    Due := NowSec + IdleSec;
  Result.Kind := ttkPending;
  Result.HasLast := HasLast;
  Result.LastSec := LastSec;
  Result.DueSec := Due;
end;

function TaskTidyOnWork(const T: TTaskTidy; NowSec: Double): TTaskTidy;
begin
  Result := TaskTidyOnWorkWith(T, NowSec, TASK_IDLE_SEC, TASK_IDLE_MIN_GAP_SEC);
end;

function TaskTidyWait(const T: TTaskTidy; NowSec: Double; HasHook: Boolean): Double;
begin
  if not HasHook then Exit(-1.0);
  if T.Kind <> ttkPending then Exit(-1.0);
  if T.DueSec > NowSec then
    Result := T.DueSec - NowSec
  else
    Result := 0.0;
end;

function TaskTidyTakeDue(var T: TTaskTidy; NowSec: Double; HasHook: Boolean): Boolean;
begin
  Result := False;
  if not HasHook then Exit;
  if T.Kind <> ttkPending then Exit;
  if NowSec >= T.DueSec then
  begin
    T.Kind := ttkIdle;
    T.HasLast := True;
    T.LastSec := NowSec;
    Result := True;
  end;
end;

function TaskTidyTakeOnExit(var T: TTaskTidy; HasHook: Boolean): Boolean;
begin
  Result := False;
  if not HasHook then Exit;
  if T.Kind = ttkPending then
  begin
    T.Kind := ttkIdle;
    T.HasLast := False;
    Result := True;
  end;
end;

function RunTidyStateMachineProbe: TTaskTidy;
var
  T: TTaskTidy;
  T0, T1, T2, Idle, MinGap: Double;
begin
  T0 := 0.0;
  Idle := 10.0;
  MinGap := 180.0;
  T := TaskTidyNew;
  T1 := T0 + Idle;
  T := TaskTidyOnWorkWith(T, T0, Idle, MinGap);
  TaskTidyTakeDue(T, T1, True);
  T2 := T1 + 5.0;
  Result := TaskTidyOnWorkWith(T, T2, Idle, MinGap);
end;

function TaskProbeTidyWaitFresh: Double;
var
  T: TTaskTidy;
begin
  T := TaskTidyNew;
  Result := TaskTidyWait(T, 0.0, True);
end;

function TaskProbeTidyTakeDueFresh: Integer;
var
  T: TTaskTidy;
begin
  T := TaskTidyNew;
  if TaskTidyTakeDue(T, 0.0, True) then Result := 1 else Result := 0;
end;

function TaskProbeTidyWaitAfterWork: Double;
var
  T: TTaskTidy;
begin
  T := TaskTidyNew;
  T := TaskTidyOnWorkWith(T, 0.0, 10.0, 180.0);
  Result := TaskTidyWait(T, 0.0, True);
end;

function TaskProbeTidyTakeDueAt9s: Integer;
var
  T: TTaskTidy;
begin
  T := TaskTidyNew;
  T := TaskTidyOnWorkWith(T, 0.0, 10.0, 180.0);
  if TaskTidyTakeDue(T, 9.0, True) then Result := 1 else Result := 0;
end;

function TaskProbeTidyTakeDueAt10s: Integer;
var
  T: TTaskTidy;
begin
  T := TaskTidyNew;
  T := TaskTidyOnWorkWith(T, 0.0, 10.0, 180.0);
  if TaskTidyTakeDue(T, 10.0, True) then Result := 1 else Result := 0;
end;

function TaskProbeTidyWaitSecondWork: Double;
var
  T: TTaskTidy;
  T0, T1, T2: Double;
begin
  T0 := 0.0;
  T := TaskTidyNew;
  T := TaskTidyOnWorkWith(T, T0, 10.0, 180.0);
  T1 := T0 + 10.0;
  TaskTidyTakeDue(T, T1, True);
  T2 := T1 + 5.0;
  T := TaskTidyOnWorkWith(T, T2, 10.0, 180.0);
  Result := TaskTidyWait(T, T2, True);
end;

function TaskProbeTidyTakeDueBeforeGap: Integer;
var
  T: TTaskTidy;
  T1, T2: Double;
begin
  T := TaskTidyNew;
  T := TaskTidyOnWorkWith(T, 0.0, 10.0, 180.0);
  T1 := 10.0;
  TaskTidyTakeDue(T, T1, True);
  T2 := T1 + 5.0;
  T := TaskTidyOnWorkWith(T, T2, 10.0, 180.0);
  if TaskTidyTakeDue(T, T2 + 10.0, True) then Result := 1 else Result := 0;
end;

function TaskProbeTidyTakeOnExitPending: Integer;
var
  T: TTaskTidy;
begin
  T := RunTidyStateMachineProbe;
  if TaskTidyTakeOnExit(T, True) then Result := 1 else Result := 0;
  if TaskTidyTakeOnExit(T, True) then Exit(2);
end;

function TaskProbeIdleSec: Double;
begin
  Result := TASK_IDLE_SEC;
end;

function TaskProbeIdleMinGapSec: Double;
begin
  Result := TASK_IDLE_MIN_GAP_SEC;
end;

end.