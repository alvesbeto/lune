unit port;

{$mode objfpc}{$H+}

{ File-backed prefs load/save from crates/rune-core/src/prefs.rs (atomic write + corrupt .bad). }

interface

uses
  SysUtils, Classes, fpjson, jsonparser;

function PrefsLoadFile(const Path: string; out MovedToBad: Boolean): TJSONObject;
procedure PrefsSaveFile(const Path: string; const Root: TJSONObject);
function PrefsFileRoundTrip(const Path: string; const Key, Val: string): Boolean;
function PrefsNoTmpLeft(const Path: string): Boolean;

implementation

var
  GPrefsTmpSeq: QWord = 0;

function PrefsLoadFile(const Path: string; out MovedToBad: Boolean): TJSONObject;
var
  SL: TStringList;
  Raw: string;
  Parsed: TJSONData;
  BadPath: string;
begin
  MovedToBad := False;
  Result := TJSONObject.Create;
  if not FileExists(Path) then Exit;
  SL := TStringList.Create;
  try
    SL.LoadFromFile(Path);
    Raw := SL.Text;
    if Trim(Raw) = '' then Exit;
    try
      Parsed := GetJSON(Raw);
      if Parsed is TJSONObject then
      begin
        Result.Free;
        Result := TJSONObject(Parsed);
        Exit;
      end;
      Parsed.Free;
    except
    end;
    BadPath := Path + '.bad';
    if RenameFile(Path, BadPath) then
      MovedToBad := True
    else
    begin
      SL.Text := Raw;
      SL.SaveToFile(BadPath);
      DeleteFile(Path);
      MovedToBad := True;
    end;
  finally
    SL.Free;
  end;
end;

procedure PrefsSaveFile(const Path: string; const Root: TJSONObject);
var
  Dir, TmpPath: string;
  SL: TStringList;
begin
  Dir := ExtractFileDir(Path);
  if Dir <> '' then ForceDirectories(Dir);
  TmpPath := Path + Format('.%d.%d.tmp', [GetProcessID, GPrefsTmpSeq]);
  Inc(GPrefsTmpSeq);
  SL := TStringList.Create;
  try
    SL.Text := Root.FormatJSON;
    SL.SaveToFile(TmpPath);
    if FileExists(Path) then DeleteFile(Path);
    if not RenameFile(TmpPath, Path) then
    begin
      SL.SaveToFile(Path);
      DeleteFile(TmpPath);
    end;
  finally
    SL.Free;
  end;
end;

function PrefsNoTmpLeft(const Path: string): Boolean;
var
  SR: TSearchRec;
  Pat: string;
begin
  Pat := Path + '.*.tmp';
  Result := FindFirst(Pat, 0, SR) <> 0;
  if not Result then
    FindClose(SR);
end;

function PrefsFileRoundTrip(const Path: string; const Key, Val: string): Boolean;
var
  A, B: TJSONObject;
  Moved: Boolean;
  S: string;
begin
  if FileExists(Path) then DeleteFile(Path);
  if FileExists(Path + '.bad') then DeleteFile(Path + '.bad');
  A := TJSONObject.Create;
  try
    A.Add(Key, Val);
    PrefsSaveFile(Path, A);
    B := PrefsLoadFile(Path, Moved);
    try
      S := B.Strings[Key];
      Result := (S = Val) and (not Moved);
    finally
      B.Free;
    end;
  finally
    A.Free;
  end;
end;

end.