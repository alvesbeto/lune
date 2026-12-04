program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  V: Double;
  N: Integer;
  Policy: Integer;
  EvFin: Boolean;
begin
  if ParamCount < 1 then
  begin
    WriteLn(StdErr, 'usage: harness <cases.jsonl>');
    Halt(2);
  end;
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
          if FnName = 'sanitize_long_press' then
            OutObj.Add('ok', SanitizeLongPress(Args.Floats[0]))
          else if FnName = 'hold_duration' then
            OutObj.Add('ok', HoldDuration(Args.Integers[0], Args.Floats[1]))
          else if FnName = 'compensated_hold_due' then
            OutObj.Add('ok', CompensatedHoldDue(
              Args.Floats[0], Args.Floats[1], Args.Integers[2], Args.Floats[3],
              Args.Booleans[4]))
          else if FnName = 'hold_start_state' then
            OutObj.Add('ok', HoldStartState(
              Args.Floats[0], Args.Floats[1], Args.Integers[2], Args.Floats[3],
              Args.Booleans[4]))
          else if FnName = 'hold_start_due' then
            OutObj.Add('ok', HoldStartDue(
              Args.Floats[0], Args.Floats[1], Args.Integers[2], Args.Floats[3],
              Args.Booleans[4]))
          else if FnName = 'hold_tick_result' then
            OutObj.Add('ok', HoldTickResult(
              Args.Integers[0], Args.Floats[1], Args.Floats[2],
              Args.Integers[3], Args.Integers[4]))
          else if FnName = 'hold_cancel_state' then
            OutObj.Add('ok', HoldCancelState(Args.Integers[0]))
          else if FnName = 'hold_confirm_result' then
            OutObj.Add('ok', HoldConfirmResult(
              Args.Integers[0], Args.Integers[1], Args.Integers[2]))
          else if FnName = 'hold_host_result' then
            OutObj.Add('ok', HoldHostResult(Args.Integers[0]))
          else
            raise Exception.Create('unknown fn: ' + FnName);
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