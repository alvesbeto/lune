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
  if ParamCount < 1 then
    Halt(2);
  SL := TStringList.Create;
  Acc := TStringList.Create;
  try
    SL.LoadFromFile(ParamStr(1));
    for I := 0 to SL.Count - 1 do
    begin
      Line := Trim(SL[I]);
      if Line = '' then
        Continue;
      Data := GetJSON(Line);
      try
        Obj := TJSONObject(Data);
        FnName := Obj.Strings['fn'];
        OutObj := TJSONObject.Create;
        try
          OutObj.Add('fn', FnName);
          if FnName = 'answer_lands_only_while_attempt_runs' then
            OutObj.Add('ok', LatestProbeAnswerLandsOnlyWhileAttemptRuns)
          else if FnName = 'answer_after_cancel' then
            OutObj.Add('ok', LatestProbeAnswerAfterCancel)
          else if FnName = 'waiting_starts_once_drops_untaken' then
            OutObj.Add('ok', LatestProbeWaitingStartsOnceDropsUntaken)
          else if FnName = 'none_or_panic_no_wake' then
            OutObj.Add('ok', LatestProbeNoneOrPanicNoWake)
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
      Write(Acc.Text);
  finally
    Acc.Free;
    SL.Free;
  end;
end.