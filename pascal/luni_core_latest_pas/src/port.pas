unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/latest.rs — native Slot request/land fencing
  (mirrors latest/tests.rs slot helpers, without pool/debounce). }

interface

uses
  SysUtils;

type
  TLuniAttempt = LongWord;

  TLuniSeq = record
    Value: LongWord;
  end;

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

procedure LatestSeqInit(out S: TLuniSeq);
function LatestSeqNext(var S: TLuniSeq): TLuniAttempt;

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

function LatestProbeAnswerLandsOnlyWhileAttemptRuns: Boolean;
function LatestProbeAnswerAfterCancel: Boolean;
function LatestProbeWaitingStartsOnceDropsUntaken: Boolean;
function LatestProbeNoneOrPanicNoWake: Boolean;

implementation

procedure LatestSeqInit(out S: TLuniSeq);
begin
  S.Value := 0;
end;

function LatestSeqNext(var S: TLuniSeq): TLuniAttempt;
begin
  Inc(S.Value);
  Result := S.Value;
end;

procedure LatestSlotInit(out S: TLatestSlot);
begin
  LatestSeqInit(S.Seq);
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
  Attempt := LatestSeqNext(S.Seq);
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
  Landed := (Mode = llmOkSome);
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

function LatestProbeAnswerLandsOnlyWhileAttemptRuns: Boolean;
var
  S: TLatestSlot;
  A1, A2: TLuniAttempt;
  L: TLatestLandResult;
begin
  LatestSlotInit(S);
  LatestSlotSetWaker(S, True);
  LatestSlotWait(S, 1);
  A1 := LatestSlotStart(S);
  if A1 = 0 then Exit(False);
  LatestSlotWait(S, 2);
  L := LatestSlotLand(S, A1, llmOkSome, 1);
  if (not L.StaleHas) or (L.StaleValue <> 1) then Exit(False);
  if S.Kind <> lrkWaiting then Exit(False);
  A2 := LatestSlotStart(S);
  if A2 = 0 then Exit(False);
  L := LatestSlotLand(S, A1, llmOkSome, 1);
  if L.DidWake then Exit(False);
  L := LatestSlotLand(S, A2, llmOkSome, 2);
  if not L.DidWake then Exit(False);
  if not LatestSlotSettledHas(S) or (not S.SettledHas) or (S.SettledValue <> 2) then Exit(False);
  L := LatestSlotLand(S, A2, llmOkSome, 3);
  if L.DidWake then Exit(False);
  if S.SettledValue <> 2 then Exit(False);
  Result := True;
end;

function LatestProbeAnswerAfterCancel: Boolean;
var
  S: TLatestSlot;
  Running: TLuniAttempt;
  L: TLatestLandResult;
  Started: TLuniAttempt;
begin
  LatestSlotInit(S);
  LatestSlotWait(S, 1);
  Running := LatestSlotStart(S);
  LatestSlotCancel(S);
  L := LatestSlotLand(S, Running, llmOkSome, 1);
  if (not L.StaleHas) or (L.StaleValue <> 1) then Exit(False);
  if not LatestSlotSettledIsNone(S) then Exit(False);
  LatestSlotWait(S, 2);
  LatestSlotCancel(S);
  Started := LatestSlotStart(S);
  Result := Started = 0;
end;

function LatestProbeWaitingStartsOnceDropsUntaken: Boolean;
var
  S: TLatestSlot;
  First: TLuniAttempt;
  L: TLatestLandResult;
  Again: TLuniAttempt;
begin
  LatestSlotInit(S);
  LatestSlotWait(S, 1);
  First := LatestSlotStart(S);
  Again := LatestSlotStart(S);
  if Again <> 0 then Exit(False);
  L := LatestSlotLand(S, First, llmOkSome, 1);
  if L.DidWake or L.StaleHas then Exit(False);
  LatestSlotWait(S, 2);
  Result := not LatestSlotSettledHas(S);
end;

function LatestProbeNoneOrPanicNoWake: Boolean;
var
  S: TLatestSlot;
  A, B: TLuniAttempt;
  L: TLatestLandResult;
begin
  LatestSlotInit(S);
  LatestSlotSetWaker(S, True);
  LatestSlotWait(S, 1);
  A := LatestSlotStart(S);
  L := LatestSlotLand(S, A, llmOkNone, 0);
  if L.DidWake then Exit(False);
  if not LatestSlotSettledIsNone(S) then Exit(False);
  LatestSlotWait(S, 2);
  B := LatestSlotStart(S);
  L := LatestSlotLand(S, B, llmErr, 0);
  if L.DidWake then Exit(False);
  if not LatestSlotSettledIsNone(S) then Exit(False);
  Result := S.WakeCount = 0;
end;

end.