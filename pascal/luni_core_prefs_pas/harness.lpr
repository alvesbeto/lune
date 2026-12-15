program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj, EnvObj: TJSONObject;
  Args: TJSONArray;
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
        Args := Obj.Arrays['args'];
        OutObj := TJSONObject.Create;
        try
          OutObj.Add('fn', FnName);
          if FnName = 'sanitize' then
            OutObj.Add('ok', PrefsSanitize(Args.Strings[0]))
          else if FnName = 'store_key' then
            OutObj.Add('ok', PrefsStoreKey(Args.Strings[0]))
          else if FnName = 'config_dir' then
          begin
            EnvObj := TJSONObject(Args.Items[0].Clone);
            try
              OutObj.Add('ok', ConfigDirFromEnv(EnvObj));
            finally
              EnvObj.Free;
            end;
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