unit luni_core_dirs;

{$mode objfpc}{$H+}

{ XDG / RUNE_DIRS_ROOT folder resolution from crates/rune-core/src/dirs.rs (Linux path). }

interface

uses
  SysUtils;

const
  LUNI_DIRS_ROOT_ENV = 'RUNE_DIRS_ROOT';

function SanitizeAppId(const AppId: string): string;
function XdgConfigHome(const EnvKey, EnvValue: string): string;
function RootedAppConfig(const Root, AppId: string): string;

implementation

function IsAbsPath(const P: string): Boolean;
begin
  Result := (P <> '') and (P[1] = '/');
end;

function SanitizeAppId(const AppId: string): string;
var
  Src, Id: string;
  I, NewLen: Integer;
  Ch: Char;
begin
  Src := Trim(AppId);
  Id := '';
  for I := 1 to Length(Src) do
  begin
    Ch := Src[I];
    if (Ord(Ch) < 32) or (Ch in ['/', '\', ':', '*', '?', '"', '<', '>', '|']) then
      Id := Id + '_'
    else
      Id := Id + Ch;
  end;
  NewLen := Length(Id);
  while (NewLen > 0) and ((Id[NewLen] = '.') or (Id[NewLen] in [#9, #10, #13, ' '])) do
    Dec(NewLen);
  Id := Copy(Id, 1, NewLen);
  if Id = '' then Result := 'app' else Result := Id;
end;

function XdgConfigHome(const EnvKey, EnvValue: string): string;
begin
  if (EnvKey <> 'XDG_CONFIG_HOME') then Exit('');
  if (EnvValue = '') or not IsAbsPath(EnvValue) then Exit('');
  Result := EnvValue;
end;

function RootedAppConfig(const Root, AppId: string): string;
var
  CleanRoot, CleanId: string;
begin
  CleanId := SanitizeAppId(AppId);
  CleanRoot := ExcludeTrailingPathDelimiter(Root);
  Result := CleanRoot + DirectorySeparator + 'config' + DirectorySeparator + CleanId;
end;

end.