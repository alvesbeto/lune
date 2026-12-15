unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/prefs.rs (sanitize, store key, config_dir lookup). }

interface

uses
  SysUtils, Classes, fpjson;

function PrefsSanitize(const AppId: string): string;
function PrefsStoreKey(const AppId: string): string;
function ConfigDirFromEnv(const Env: TJSONObject): string;

implementation

function IsAbsPath(const P: string): Boolean;
begin
  Result := (P <> '') and ((P[1] = '/') or ((Length(P) >= 3) and (P[2] = ':')));
end;

function EnvGet(const Env: TJSONObject; const Key: string): string;
var
  D: TJSONData;
begin
  D := Env.Find(Key);
  if D = nil then Exit('');
  Result := D.AsString;
end;

function PrefsSanitize(const AppId: string): string;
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

function PrefsStoreKey(const AppId: string): string;
begin
  Result := 'rune.prefs.' + PrefsSanitize(AppId);
end;

function XdgConfigHomeFromEnv(const Env: TJSONObject): string;
var
  V: string;
begin
  V := EnvGet(Env, 'XDG_CONFIG_HOME');
  if (V = '') or not IsAbsPath(V) then Exit('');
  Result := V;
end;

function ConfigDirFromEnv(const Env: TJSONObject): string;
var
  V, Home, Xdg: string;
begin
  V := EnvGet(Env, 'RUNE_PREFS_DIR');
  if V <> '' then Exit(ExcludeTrailingPathDelimiter(V));
  V := EnvGet(Env, 'RUNE_DIRS_ROOT');
  if V <> '' then Exit(ExcludeTrailingPathDelimiter(V) + '/config');
  Xdg := XdgConfigHomeFromEnv(Env);
  if Xdg <> '' then Exit(ExcludeTrailingPathDelimiter(Xdg));
  Home := EnvGet(Env, 'HOME');
  if Home = '' then Exit('');
  Result := ExcludeTrailingPathDelimiter(Home) + '/.config';
end;

end.