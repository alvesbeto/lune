unit luni_core_env;

{$mode objfpc}{$H+}

{ Process environment — parity with crates/rune-core/src/env.rs (native hosts). }

interface

uses
  SysUtils;

function EnvVar(const Name: string): string;
function EnvVarSet(const Name: string): Boolean;
function EnvFlag(const Name: string): Boolean;

implementation

function libc_getenv(name: PChar): PChar; cdecl; external 'c' name 'getenv';

function EnvVar(const Name: string): string;
var
  P: PChar;
begin
  P := libc_getenv(PChar(Name));
  if P = nil then Result := ''
  else Result := string(P);
end;

function EnvVarSet(const Name: string): Boolean;
begin
  Result := EnvVar(Name) <> '';
end;

function EnvFlag(const Name: string): Boolean;
var
  V: string;
begin
  V := EnvVar(Name);
  Result := (V = '1') or (V = 'true') or (V = 'TRUE') or (V = 'yes');
end;

end.