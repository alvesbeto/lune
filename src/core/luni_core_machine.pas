unit luni_core_machine;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/machine.rs for Luni.
  Explicit state machine fencing primitives: Attempt & Seq so stale timers or
  async replies never match a newer state. }

interface

type
  TLuniAttempt = LongWord;

  TLuniSeq = record
    Value: LongWord;
  end;

procedure SeqInit(out S: TLuniSeq);
function SeqNext(var S: TLuniSeq): TLuniAttempt;
function SeqCurrent(const S: TLuniSeq): TLuniAttempt;

implementation

procedure SeqInit(out S: TLuniSeq);
begin
  S.Value := 0;
end;

function SeqNext(var S: TLuniSeq): TLuniAttempt;
begin
  Inc(S.Value);
  Result := S.Value;
end;

function SeqCurrent(const S: TLuniSeq): TLuniAttempt;
begin
  Result := S.Value;
end;

end.
