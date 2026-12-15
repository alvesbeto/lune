unit luni_core_machine;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/machine.rs for Luni.
  Explicit state machine fencing primitives: Attempt & Seq, plus ordered Effects
  buffers for transition outputs. }

interface

uses
  SysUtils, Classes, Math;

type
  TIntDynArray = array of Integer;

  TLuniAttempt = LongWord;

  TLuniSeq = record
    Value: LongWord;
  end;

  TEffectsKind = (
    ekNone,
    ekOne,
    ekTwo,
    ekMany
  );

  TEffects = record
    Kind: TEffectsKind;
    A, B: Integer;
    Many: TIntDynArray;
  end;

procedure SeqInit(out S: TLuniSeq);
function SeqNext(var S: TLuniSeq): TLuniAttempt;
function SeqCurrent(const S: TLuniSeq): TLuniAttempt;

procedure EffectsInitNone(out E: TEffects);
function EffectsIsEmpty(const E: TEffects): Boolean;
procedure EffectsPush(var E: TEffects; Value: Integer);
procedure EffectsClearMany(var E: TEffects);
function EffectsCollect(const E: TEffects): TIntDynArray;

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

procedure EffectsInitNone(out E: TEffects);
begin
  E.Kind := ekNone;
  E.A := 0;
  E.B := 0;
  SetLength(E.Many, 0);
end;

function EffectsIsEmpty(const E: TEffects): Boolean;
begin
  case E.Kind of
    ekNone:
      Result := True;
    ekMany:
      Result := Length(E.Many) = 0;
  else
    Result := False;
  end;
end;

procedure EffectsPush(var E: TEffects; Value: Integer);
var
  Prev: TEffects;
begin
  Prev := E;
  case Prev.Kind of
    ekNone:
    begin
      E.Kind := ekOne;
      E.A := Value;
      E.B := 0;
      SetLength(E.Many, 0);
    end;
    ekOne:
    begin
      E.Kind := ekTwo;
      E.A := Prev.A;
      E.B := Value;
      SetLength(E.Many, 0);
    end;
    ekTwo:
    begin
      E.Kind := ekMany;
      SetLength(E.Many, 3);
      E.Many[0] := Prev.A;
      E.Many[1] := Prev.B;
      E.Many[2] := Value;
      E.A := 0;
      E.B := 0;
    end;
    ekMany:
    begin
      E.Kind := ekMany;
      E.Many := Copy(Prev.Many, 0, Max(0, Length(Prev.Many)));
      SetLength(E.Many, Length(E.Many) + 1);
      E.Many[High(E.Many)] := Value;
      E.A := 0;
      E.B := 0;
    end;
  end;
end;

procedure EffectsClearMany(var E: TEffects);
begin
  if E.Kind = ekMany then
    SetLength(E.Many, 0);
end;

function EffectsCollect(const E: TEffects): TIntDynArray;
begin
  case E.Kind of
    ekNone:
      SetLength(Result, 0);
    ekOne:
    begin
      SetLength(Result, 1);
      Result[0] := E.A;
    end;
    ekTwo:
    begin
      SetLength(Result, 2);
      Result[0] := E.A;
      Result[1] := E.B;
    end;
    ekMany:
      Result := Copy(E.Many, 0, Max(0, Length(E.Many)));
  else
    SetLength(Result, 0);
  end;
end;

end.