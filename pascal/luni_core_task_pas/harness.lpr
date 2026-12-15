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
          if FnName = 'tidy_wait_fresh' then
            OutObj.Add('ok', TaskProbeTidyWaitFresh)
          else if FnName = 'tidy_take_due_fresh' then
            OutObj.Add('ok', TaskProbeTidyTakeDueFresh)
          else if FnName = 'tidy_wait_after_work' then
            OutObj.Add('ok', TaskProbeTidyWaitAfterWork)
          else if FnName = 'tidy_take_due_9s' then
            OutObj.Add('ok', TaskProbeTidyTakeDueAt9s)
          else if FnName = 'tidy_take_due_10s' then
            OutObj.Add('ok', TaskProbeTidyTakeDueAt10s)
          else if FnName = 'tidy_wait_second_work' then
            OutObj.Add('ok', TaskProbeTidyWaitSecondWork)
          else if FnName = 'tidy_take_due_before_gap' then
            OutObj.Add('ok', TaskProbeTidyTakeDueBeforeGap)
          else if FnName = 'tidy_take_on_exit_pending' then
            OutObj.Add('ok', TaskProbeTidyTakeOnExitPending)
          else if FnName = 'idle_sec' then
            OutObj.Add('ok', TaskProbeIdleSec)
          else if FnName = 'idle_min_gap_sec' then
            OutObj.Add('ok', TaskProbeIdleMinGapSec)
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