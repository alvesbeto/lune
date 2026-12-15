unit port;

{ From: crates/rune-core/src/env.rs (rust) }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, fpjson;

function libc_setenv(name: PChar; value: PChar; replace: Integer): Integer; cdecl; external 'c' name 'setenv';
function libc_unsetenv(name: PChar): Integer; cdecl; external 'c' name 'unsetenv';
function libc_getenv(name: PChar): PChar; cdecl; external 'c' name 'getenv';

function EnvVar(const Name: string): string;
function EnvVarSet(const Name: string): Boolean;
function EnvFlag(const Name: string): Boolean;

function EnvProbeFlagTrueLower: Boolean;
function EnvProbeFlagTrueUpper: Boolean;
function EnvProbeFlagOne: Boolean;
function EnvProbeFlagYes: Boolean;
function EnvProbeFlagFalseZero: Boolean;
function EnvProbeFlagUnset: Boolean;
function EnvProbeVarRoundTrip: TJSONObject;
function EnvProbeVarEmptyUnset: Boolean;

implementation

const
  PROBE_KEY = 'LUNI_ENV_PROBE_7F3A';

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

procedure EnvPut(const Name, Value: string);
begin
  if Value = '' then
    libc_unsetenv(PChar(Name))
  else
    libc_setenv(PChar(Name), PChar(Value), 1);
end;

procedure EnvProbePrepare;
begin
  EnvPut(PROBE_KEY + '_TRUE', 'true');
  EnvPut(PROBE_KEY + '_TRUEU', 'TRUE');
  EnvPut(PROBE_KEY + '_ONE', '1');
  EnvPut(PROBE_KEY + '_YES', 'yes');
  EnvPut(PROBE_KEY + '_ZERO', '0');
  EnvPut(PROBE_KEY + '_VAL', 'luni-env-probe');
  EnvPut(PROBE_KEY + '_EMPTY', '');
end;

procedure EnvProbeClear;
begin
  EnvPut(PROBE_KEY + '_TRUE', '');
  EnvPut(PROBE_KEY + '_TRUEU', '');
  EnvPut(PROBE_KEY + '_ONE', '');
  EnvPut(PROBE_KEY + '_YES', '');
  EnvPut(PROBE_KEY + '_ZERO', '');
  EnvPut(PROBE_KEY + '_VAL', '');
  EnvPut(PROBE_KEY + '_EMPTY', '');
  EnvPut(PROBE_KEY + '_MISSING', '');
end;

function EnvProbeFlagTrueLower: Boolean;
begin
  EnvProbePrepare;
  try
    Result := EnvFlag(PROBE_KEY + '_TRUE');
  finally
    EnvProbeClear;
  end;
end;

function EnvProbeFlagTrueUpper: Boolean;
begin
  EnvProbePrepare;
  try
    Result := EnvFlag(PROBE_KEY + '_TRUEU');
  finally
    EnvProbeClear;
  end;
end;

function EnvProbeFlagOne: Boolean;
begin
  EnvProbePrepare;
  try
    Result := EnvFlag(PROBE_KEY + '_ONE');
  finally
    EnvProbeClear;
  end;
end;

function EnvProbeFlagYes: Boolean;
begin
  EnvProbePrepare;
  try
    Result := EnvFlag(PROBE_KEY + '_YES');
  finally
    EnvProbeClear;
  end;
end;

function EnvProbeFlagFalseZero: Boolean;
begin
  EnvProbePrepare;
  try
    Result := EnvFlag(PROBE_KEY + '_ZERO');
  finally
    EnvProbeClear;
  end;
end;

function EnvProbeFlagUnset: Boolean;
begin
  EnvProbeClear;
  Result := EnvFlag(PROBE_KEY + '_MISSING');
end;

function EnvProbeVarRoundTrip: TJSONObject;
begin
  EnvProbePrepare;
  try
    Result := TJSONObject.Create;
    Result.Add('has', EnvVarSet(PROBE_KEY + '_VAL'));
    Result.Add('val', EnvVar(PROBE_KEY + '_VAL'));
  finally
    EnvProbeClear;
  end;
end;

function EnvProbeVarEmptyUnset: Boolean;
begin
  EnvProbePrepare;
  try
    Result := EnvVarSet(PROBE_KEY + '_EMPTY');
  finally
    EnvProbeClear;
  end;
end;

end.