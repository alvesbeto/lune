program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL, Acc: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
begin
  if ParamCount < 1 then Halt(2);
  SL := TStringList.Create;
  Acc := TStringList.Create;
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
          if FnName = 'cold_default_empty' then
            OutObj.Add('ok', ColdProbeDefaultEmpty)
          else if FnName = 'cold_from_owned' then
            OutObj.Add('ok', ColdProbeFromOwned)
          else if FnName = 'cold_clone_share' then
            OutObj.Add('ok', ColdProbeCloneShare)
          else if FnName = 'cold_mut_cow' then
            OutObj.Add('ok', ColdProbeMutCow)
          else if FnName = 'cold_into_owned_unique' then
            OutObj.Add('ok', ColdProbeIntoOwnedUnique)
          else if FnName = 'cold_get_mut_if_empty' then
            OutObj.Add('ok', ColdProbeGetMutIfEmpty)
          else if FnName = 'cold_deref_mut_inserts' then
            OutObj.Add('ok', ColdProbeDerefMutInserts)
          else if FnName = 'shared_clone_share' then
            OutObj.Add('ok', ColdProbeSharedCloneShare)
          else if FnName = 'shared_mut_cow' then
            OutObj.Add('ok', ColdProbeSharedMutCow)
          else
            Halt(1);
          Acc.Add(OutObj.AsJSON);
        finally
          OutObj.Free;
        end;
      finally
        Data.Free;
      end;
    end;
    if Acc.Count > 0 then
    begin
      Write(Acc.Text);
      if not Acc[Acc.Count - 1].EndsWith(LineEnding) then
        Write(LineEnding);
      Flush(Output);
    end;
  finally
    Acc.Free;
    SL.Free;
  end;
end.