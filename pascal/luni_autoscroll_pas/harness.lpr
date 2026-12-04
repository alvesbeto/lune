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
  Views: TAutoscrollViewports;
  Vx, Vy: Single;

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
          if FnName = 'autoscroll_speed' then
            OutObj.Add('ok', AutoscrollSpeed(Args.Floats[0]))
          else if FnName = 'autoscroll_velocity_y' then
          begin
            Views.HNode := Args.Integers[0];
            Views.VNode := Args.Integers[1];
            AutoscrollVelocity(Views, Args.Floats[2], Args.Floats[3], Args.Floats[4],
              Args.Floats[5], Vx, Vy);
            OutObj.Add('ok', Vy);
          end
          else if FnName = 'autoscroll_velocity_x' then
          begin
            Views.HNode := Args.Integers[0];
            Views.VNode := Args.Integers[1];
            AutoscrollVelocity(Views, Args.Floats[2], Args.Floats[3], Args.Floats[4],
              Args.Floats[5], Vx, Vy);
            OutObj.Add('ok', Vx);
          end
          else if FnName = 'autoscroll_room_rearms' then
            OutObj.Add('ok', AutoscrollRoomRearmsScenario)
          else if FnName = 'autoscroll_pan_cursor' then
            OutObj.Add('ok', AutoscrollPanCursorKind(
              Args.Integers[0] <> 0, Args.Integers[1] <> 0,
              Args.Floats[2], Args.Floats[3]))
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