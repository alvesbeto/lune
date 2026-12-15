unit luni_core_latest;

{$mode objfpc}{$H+}

{ Latest-wins slot fencing (native path): request supersession, attempt matching,
  and land semantics ported from crates/rune-core/src/latest.rs. Pool/debounce
  deferred; see latest/pool.rs for worker scheduling. Zero LCL. }

interface

uses
  SysUtils, luni_core_machine;

type
  TLatestRequestKind = (lrkSettled, lrkWaiting, lrkRunning);

  TLatestLandMode = (llmOkSome, llmOkNone, llmErr);

  TLatestLandResult = record
    DidWake: Boolean;
    StaleHas: Boolean;
    StaleValue: LongWord;
  end;

  TLatestSlot = record
    Seq: TLuniSeq;
    Kind: TLatestRequestKind;
    Attempt: TLuniAttempt;
    PendingValue: LongWord;
    SettledHas: Boolean;
    SettledValue: LongWord;
    WakeCount: Integer;
    Landings: Integer;
    HasWaker: Boolean;
  end;

procedure LatestSlotInit(out S: TLatestSlot);
procedure LatestSlotSetWaker(var S: TLatestSlot; HasWaker: Boolean);
procedure LatestSlotWait(var S: TLatestSlot; Value: LongWord);
function LatestSlotStart(var S: TLatestSlot): TLuniAttempt;
procedure LatestSlotCancel(var S: TLatestSlot);
function LatestSlotRuns(const S: TLatestSlot; Attempt: TLuniAttempt): Boolean;
function LatestSlotLand(var S: TLatestSlot; Attempt: TLuniAttempt; Mode: TLatestLandMode;
  Value: LongWord): TLatestLandResult;
function LatestSlotSettledHas(const S: TLatestSlot): Boolean;
function LatestSlotSettledIsNone(const S: TLatestSlot): Boolean;
function LatestSlotSettledValue(const S: TLatestSlot): LongWord;

implementation

procedure LatestSlotInit(out S: TLatestSlot);
begin
  SeqInit(S.Seq);
  S.Kind := lrkSettled;
  S.Attempt := 0;
  S.PendingValue := 0;
  S.SettledHas := False;
  S.SettledValue := 0;
  S.WakeCount := 0;
  S.Landings := 0;
  S.HasWaker := False;
end;

procedure LatestSlotSetWaker(var S: TLatestSlot; HasWaker: Boolean);
begin
  S.HasWaker := HasWaker;
end;

procedure LatestSlotWait(var S: TLatestSlot; Value: LongWord);
var
  Attempt: TLuniAttempt;
begin
  Attempt := SeqNext(S.Seq);
  S.Kind := lrkWaiting;
  S.Attempt := Attempt;
  S.PendingValue := Value;
end;

function LatestSlotStart(var S: TLatestSlot): TLuniAttempt;
begin
  Result := 0;
  if S.Kind <> lrkWaiting then
    Exit;
  Result := S.Attempt;
  S.Kind := lrkRunning;
end;

procedure LatestSlotCancel(var S: TLatestSlot);
begin
  S.Kind := lrkSettled;
  S.SettledHas := False;
  S.SettledValue := 0;
end;

function LatestSlotRuns(const S: TLatestSlot; Attempt: TLuniAttempt): Boolean;
begin
  Result := (S.Kind = lrkRunning) and (S.Attempt = Attempt);
end;

function LatestSlotLand(var S: TLatestSlot; Attempt: TLuniAttempt; Mode: TLatestLandMode;
  Value: LongWord): TLatestLandResult;
var
  AnswerHas: Boolean;
  AnswerValue: LongWord;
  Landed: Boolean;
begin
  Result.DidWake := False;
  Result.StaleHas := False;
  Result.StaleValue := 0;
  Inc(S.Landings);
  if Mode = llmOkSome then
  begin
    AnswerHas := True;
    AnswerValue := Value;
  end
  else
  begin
    AnswerHas := False;
    AnswerValue := 0;
  end;
  if not LatestSlotRuns(S, Attempt) then
  begin
    if Mode = llmOkSome then
    begin
      Result.StaleHas := True;
      Result.StaleValue := Value;
    end;
    Exit;
  end;
  Landed := Mode = llmOkSome;
  S.Kind := lrkSettled;
  S.SettledHas := AnswerHas;
  S.SettledValue := AnswerValue;
  if Landed and S.HasWaker then
  begin
    Inc(S.WakeCount);
    Result.DidWake := True;
  end;
end;

function LatestSlotSettledHas(const S: TLatestSlot): Boolean;
begin
  Result := S.Kind = lrkSettled;
end;

function LatestSlotSettledIsNone(const S: TLatestSlot): Boolean;
begin
  Result := LatestSlotSettledHas(S) and not S.SettledHas;
end;

function LatestSlotSettledValue(const S: TLatestSlot): LongWord;
begin
  Result := S.SettledValue;
end;

end.