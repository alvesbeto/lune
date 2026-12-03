unit luni_input_dispatch;

{$mode objfpc}{$H+}

{ Native pointer/keyboard dispatch policy helpers ported from
  crates/rune/src/window/keyboard_dispatch.rs (parse_immediate_or_batched) and
  crates/rune/src/window/pointer_dispatch.rs (PointerDispatch). }

interface

type
  TLuniPointerDispatch = (
    pdBatched,
    pdImmediate
  );

  { Mirrors Rust Option<bool> from parse_immediate_or_batched. }
  TParseImmediateOrBatchedResult = (
    pibUnset,
    pibImmediate,
    pibBatched
  );

const
  LUNI_POINTER_DISPATCH_ENV = 'RUNE_POINTER_DISPATCH';
  LUNI_KEYBOARD_DISPATCH_ENV = 'RUNE_KEYBOARD_DISPATCH';

function DefaultPointerDispatch: TLuniPointerDispatch;
function ParseImmediateOrBatched(const Raw: string): TParseImmediateOrBatchedResult;
function ResolvePointerDispatch(BuilderValue: TLuniPointerDispatch;
  const EnvOverride: string): TLuniPointerDispatch;
function PointerDispatchIsImmediate(Mode: TLuniPointerDispatch): Boolean;
function PointerDispatchFromParse(BuilderValue: TLuniPointerDispatch;
  Parsed: TParseImmediateOrBatchedResult): TLuniPointerDispatch;

implementation

uses
  SysUtils;

function DefaultPointerDispatch: TLuniPointerDispatch;
begin
  Result := pdBatched;
end;

function SameToken(const A, B: string): Boolean;
begin
  Result := SameText(Trim(A), B);
end;

function ParseImmediateOrBatched(const Raw: string): TParseImmediateOrBatchedResult;
var
  T: string;
begin
  T := Trim(Raw);
  if T = '' then Exit(pibUnset);
  if SameToken(T, 'immediate') or (T = '1') or SameToken(T, 'true') or
     SameToken(T, 'yes') or SameToken(T, 'on') then
    Exit(pibImmediate);
  if SameToken(T, 'batched') or (T = '0') or SameToken(T, 'false') or
     SameToken(T, 'no') or SameToken(T, 'off') then
    Exit(pibBatched);
  Result := pibUnset;
end;

function PointerDispatchFromParse(BuilderValue: TLuniPointerDispatch;
  Parsed: TParseImmediateOrBatchedResult): TLuniPointerDispatch;
begin
  case Parsed of
    pibImmediate: Result := pdImmediate;
    pibBatched: Result := pdBatched;
  else
    Result := BuilderValue;
  end;
end;

function ResolvePointerDispatch(BuilderValue: TLuniPointerDispatch;
  const EnvOverride: string): TLuniPointerDispatch;
begin
  Result := PointerDispatchFromParse(BuilderValue, ParseImmediateOrBatched(EnvOverride));
end;

function PointerDispatchIsImmediate(Mode: TLuniPointerDispatch): Boolean;
begin
  Result := Mode = pdImmediate;
end;

end.