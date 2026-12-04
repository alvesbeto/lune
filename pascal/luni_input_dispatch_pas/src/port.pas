unit port;

{$mode objfpc}{$H+}

{ Port of parse_immediate_or_batched + PointerDispatch::resolve from
  crates/rune/src/window/keyboard_dispatch.rs and pointer_dispatch.rs. }

interface

uses
  SysUtils;

function ParseImmediateOrBatched(const Raw: string): Integer;
{ Returns -1 unset, 0 batched, 1 immediate. }

function PointerDispatchResolve(BuilderImmediate: Boolean; const EnvOverride: string): Boolean;
function KeyboardDispatchResolve(BuilderImmediate: Boolean; const EnvOverride: string): Boolean;
{ Effective is_immediate after RUNE_POINTER_DISPATCH / RUNE_KEYBOARD_DISPATCH kill switch. }

function DispatchDefaultOrd: Integer;
function DispatchFromParse(BuilderImmediate: Boolean; Parsed: Integer): Integer;
function DispatchIsImmediateOrd(Immediate: Boolean): Integer;

function ShouldRedrawAfterPolledKeys(KeysQueued, HasEventLoop, ImmediateDrained: Boolean): Boolean;

implementation

function SameToken(const A, B: string): Boolean;
begin
  Result := SameText(Trim(A), B);
end;

function ParseImmediateOrBatched(const Raw: string): Integer;
var
  T: string;
begin
  T := Trim(Raw);
  if T = '' then Exit(-1);
  if SameToken(T, 'immediate') or (T = '1') or SameToken(T, 'true') or
     SameToken(T, 'yes') or SameToken(T, 'on') then
    Exit(1);
  if SameToken(T, 'batched') or (T = '0') or SameToken(T, 'false') or
     SameToken(T, 'no') or SameToken(T, 'off') then
    Exit(0);
  Result := -1;
end;

function PointerDispatchResolve(BuilderImmediate: Boolean; const EnvOverride: string): Boolean;
var
  Parsed: Integer;
begin
  Result := BuilderImmediate;
  Parsed := ParseImmediateOrBatched(EnvOverride);
  if Parsed = 1 then Exit(True);
  if Parsed = 0 then Exit(False);
end;

function KeyboardDispatchResolve(BuilderImmediate: Boolean; const EnvOverride: string): Boolean;
begin
  Result := PointerDispatchResolve(BuilderImmediate, EnvOverride);
end;

function DispatchDefaultOrd: Integer;
begin
  Result := 0;
end;

function DispatchFromParse(BuilderImmediate: Boolean; Parsed: Integer): Integer;
begin
  if Parsed = 1 then Exit(1);
  if Parsed = 0 then Exit(0);
  if BuilderImmediate then Exit(1);
  Result := 0;
end;

function DispatchIsImmediateOrd(Immediate: Boolean): Integer;
begin
  if Immediate then Result := 1 else Result := 0;
end;

function ShouldRedrawAfterPolledKeys(KeysQueued, HasEventLoop, ImmediateDrained: Boolean): Boolean;
begin
  if not KeysQueued then Exit(False);
  if not HasEventLoop then Exit(True);
  Result := not ImmediateDrained;
end;

end.