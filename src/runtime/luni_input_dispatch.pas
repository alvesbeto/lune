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

  TLuniKeyboardDispatch = (
    kdBatched,
    kdImmediate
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
function DefaultKeyboardDispatch: TLuniKeyboardDispatch;
function ParseImmediateOrBatched(const Raw: string): TParseImmediateOrBatchedResult;
function ResolvePointerDispatch(BuilderValue: TLuniPointerDispatch;
  const EnvOverride: string): TLuniPointerDispatch;
function ResolveKeyboardDispatch(BuilderValue: TLuniKeyboardDispatch;
  const EnvOverride: string): TLuniKeyboardDispatch;
function PointerDispatchIsImmediate(Mode: TLuniPointerDispatch): Boolean;
function KeyboardDispatchIsImmediate(Mode: TLuniKeyboardDispatch): Boolean;
function PointerDispatchFromParse(BuilderValue: TLuniPointerDispatch;
  Parsed: TParseImmediateOrBatchedResult): TLuniPointerDispatch;
function KeyboardDispatchFromParse(BuilderValue: TLuniKeyboardDispatch;
  Parsed: TParseImmediateOrBatchedResult): TLuniKeyboardDispatch;

type
  TLuniPolledKeysDispatchProc = function(UserData: Pointer): Boolean;

{ Mirrors keyboard_dispatch::should_redraw_after_polled_keys — `KeysQueued` is whether
  fn_key/media_keys polled this turn; `DispatchImmediate` runs only when `HasEventLoop`. }
function ShouldRedrawAfterPolledKeys(KeysQueued, HasEventLoop: Boolean;
  DispatchImmediate: TLuniPolledKeysDispatchProc; UserData: Pointer): Boolean; overload;
function ShouldRedrawAfterPolledKeys(KeysQueued, HasEventLoop, ImmediateDrained: Boolean): Boolean; overload;

implementation

uses
  SysUtils;

function DefaultPointerDispatch: TLuniPointerDispatch;
begin
  Result := pdBatched;
end;

function DefaultKeyboardDispatch: TLuniKeyboardDispatch;
begin
  Result := kdBatched;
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

function KeyboardDispatchFromParse(BuilderValue: TLuniKeyboardDispatch;
  Parsed: TParseImmediateOrBatchedResult): TLuniKeyboardDispatch;
begin
  case Parsed of
    pibImmediate: Result := kdImmediate;
    pibBatched: Result := kdBatched;
  else
    Result := BuilderValue;
  end;
end;

function ResolveKeyboardDispatch(BuilderValue: TLuniKeyboardDispatch;
  const EnvOverride: string): TLuniKeyboardDispatch;
begin
  Result := KeyboardDispatchFromParse(BuilderValue, ParseImmediateOrBatched(EnvOverride));
end;

function PointerDispatchIsImmediate(Mode: TLuniPointerDispatch): Boolean;
begin
  Result := Mode = pdImmediate;
end;

function KeyboardDispatchIsImmediate(Mode: TLuniKeyboardDispatch): Boolean;
begin
  Result := Mode = kdImmediate;
end;

function ShouldRedrawAfterPolledKeys(KeysQueued, HasEventLoop, ImmediateDrained: Boolean): Boolean;
begin
  if not KeysQueued then Exit(False);
  if not HasEventLoop then Exit(True);
  Result := not ImmediateDrained;
end;

function ShouldRedrawAfterPolledKeys(KeysQueued, HasEventLoop: Boolean;
  DispatchImmediate: TLuniPolledKeysDispatchProc; UserData: Pointer): Boolean;
var
  Drained: Boolean;
begin
  if not KeysQueued then Exit(False);
  if not HasEventLoop then Exit(True);
  Drained := DispatchImmediate(UserData);
  Result := not Drained;
end;

end.