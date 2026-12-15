unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/dirs.rs (Linux/XDG + RUNE_DIRS_ROOT layout). }

interface

uses
  SysUtils, Classes, fpjson;

const
  LUNI_DIRS_ROOT_ENV = 'RUNE_DIRS_ROOT';

function DirsSanitizeAppId(const AppId: string): string;
function DirsXdgConfigHome(const Env: TJSONObject): string;
function DirsRootedConfig(const Root, AppId: string): string;
function DirsAppConfigFromEnv(const Env: TJSONObject; const AppId: string): string;

implementation

function IsAbsPath(const P: string): Boolean;
begin
  Result := (P <> '') and (P[1] = '/');
end;

function EnvGet(const Env: TJSONObject; const Key: string): string;
var
  D: TJSONData;
begin
  D := Env.Find(Key);
  if D = nil then Exit('');
  Result := D.AsString;
end;

function DirsSanitizeAppId(const AppId: string): string;
var
  Src, Id: string;
  I, NewLen: Integer;
  C: Char;
begin
  Src := Trim(AppId);
  Id := '';
  for I := 1 to Length(Src) do
  begin
    C := Src[I];
    if (Ord(C) < 32) or (C in ['/', '\', ':', '*', '?', '"', '<', '>', '|']) then
      Id := Id + '_'
    else
      Id := Id + C;
  end;
  NewLen := Length(Id);
  while (NewLen > 0) and ((Id[NewLen] = '.') or (Id[NewLen] in [#9, #10, #13, ' '])) do
    Dec(NewLen);
  Id := Copy(Id, 1, NewLen);
  if Id = '' then Result := 'app' else Result := Id;
end;

function DirsXdgConfigHome(const Env: TJSONObject): string;
var
  V: string;
begin
  V := EnvGet(Env, 'XDG_CONFIG_HOME');
  if (V = '') or not IsAbsPath(V) then Exit('');
  Result := V;
end;

function DirsRootedConfig(const Root, AppId: string): string;
var
  CleanRoot, CleanId: string;
begin
  CleanId := DirsSanitizeAppId(AppId);
  CleanRoot := ExcludeTrailingPathDelimiter(Root);
  Result := CleanRoot + '/config/' + CleanId;
end;

function DirsAppConfigFromEnv(const Env: TJSONObject; const AppId: string): string;
var
  Root, Home, Xdg, CleanId: string;
begin
  CleanId := DirsSanitizeAppId(AppId);
  Root := EnvGet(Env, LUNI_DIRS_ROOT_ENV);
  if Root <> '' then
    Exit(DirsRootedConfig(Root, AppId));
  Xdg := DirsXdgConfigHome(Env);
  if Xdg <> '' then
    Exit(ExcludeTrailingPathDelimiter(Xdg) + '/' + CleanId);
  Home := EnvGet(Env, 'HOME');
  if Home = '' then Exit('');
  Result := ExcludeTrailingPathDelimiter(Home) + '/.config/' + CleanId;
end;

end.