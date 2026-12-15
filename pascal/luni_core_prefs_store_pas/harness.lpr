program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function TempPrefsPath(const Tag: string): string;
begin
  Result := IncludeTrailingPathDelimiter(GetTempDir) +
    Format('luni-prefs-%s-%d.json', [Tag, GetProcessID]);
end;

function RunCorruptMovesBad: Boolean;
var
  Path, BadPath: string;
  SL: TStringList;
  Root: TJSONObject;
  Moved: Boolean;
begin
  Path := TempPrefsPath('corrupt');
  BadPath := Path + '.bad';
  DeleteFile(Path);
  DeleteFile(BadPath);
  SL := TStringList.Create;
  try
    SL.Text := '{ not json';
    SL.SaveToFile(Path);
  finally
    SL.Free;
  end;
  Root := PrefsLoadFile(Path, Moved);
  try
    Result := Moved and FileExists(BadPath) and (not FileExists(Path)) and
      (Root.Count = 0);
  finally
    Root.Free;
    DeleteFile(BadPath);
  end;
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName, Path: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
begin
  if ParamCount < 1 then Halt(2);
  SL := TStringList.Create;
  try
    SL.LoadFromFile(ParamStr(1));
    for I := 0 to SL.Count - 1 do
    begin
      Line := Trim(SL[I]);
      if Line = '' then Continue;
      Data := GetJSON(Line);
      try
        Obj := TJSONObject(Data);
        FnName := Obj.Strings['fn'];
        OutObj := TJSONObject.Create;
        try
          OutObj.Add('fn', FnName);
          if FnName = 'round_trip' then
          begin
            Path := TempPrefsPath('rt');
            OutObj.Add('ok', PrefsFileRoundTrip(Path, 'k', 'v'));
            DeleteFile(Path);
          end
          else if FnName = 'corrupt_bad' then
            OutObj.Add('ok', RunCorruptMovesBad)
          else if FnName = 'no_tmp_left' then
          begin
            Path := TempPrefsPath('notmp');
            DeleteFile(Path);
            OutObj.Add('ok', PrefsFileRoundTrip(Path, 'a', 'b') and PrefsNoTmpLeft(Path));
            DeleteFile(Path);
          end
          else
            Halt(1);
          WriteLn(OutObj.AsJSON);
        finally
          OutObj.Free;
        end;
      finally
        Data.Free;
      end;
    end;
  finally
    SL.Free;
  end;
end.