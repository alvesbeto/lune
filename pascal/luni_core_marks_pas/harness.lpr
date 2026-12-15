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
          if FnName = 'mark_at_count' then
            OutObj.Add('ok', MarksProbeMarkAtCount)
          else if FnName = 'mark_at_keeps_earlier' then
            OutObj.Add('ok', MarksProbeMarkAtKeepsEarlier)
          else if FnName = 'scope_starts_empty' then
            OutObj.Add('ok', MarksProbeScopeStartsEmpty)
          else if FnName = 'on_display_first_wins' then
            OutObj.Add('ok', MarksProbeOnDisplayFirstWins)
          else if FnName = 'presented_stops_counting' then
            OutObj.Add('ok', MarksProbePresentedStopsCounting)
          else if FnName = 'loop_waits_input_ready' then
            OutObj.Add('ok', MarksProbeLoopWaitsInputReady)
          else if FnName = 'second_scope_empty' then
            OutObj.Add('ok', MarksProbeSecondScopeEmpty)
          else if FnName = 'note_first_wins' then
            OutObj.Add('ok', MarksProbeNoteFirstWins)
          else if FnName = 'add_metric_sums' then
            OutObj.Add('ok', MarksProbeAddMetricSums)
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