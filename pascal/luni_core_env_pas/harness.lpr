program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  Acc: TStringList;
  SL: TStringList;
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
          if FnName = 'flag_true_lower' then
            OutObj.Add('ok', EnvProbeFlagTrueLower)
          else if FnName = 'flag_true_upper' then
            OutObj.Add('ok', EnvProbeFlagTrueUpper)
          else if FnName = 'flag_one' then
            OutObj.Add('ok', EnvProbeFlagOne)
          else if FnName = 'flag_yes' then
            OutObj.Add('ok', EnvProbeFlagYes)
          else if FnName = 'flag_false_zero' then
            OutObj.Add('ok', EnvProbeFlagFalseZero)
          else if FnName = 'flag_unset' then
            OutObj.Add('ok', EnvProbeFlagUnset)
          else if FnName = 'var_roundtrip' then
            OutObj.Add('ok', EnvProbeVarRoundTrip)
          else if FnName = 'var_empty_unset' then
            OutObj.Add('ok', EnvProbeVarEmptyUnset)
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
    if Acc.Count > 0 then Write(Acc.Text);
  finally
    Acc.Free;
    SL.Free;
  end;
end.