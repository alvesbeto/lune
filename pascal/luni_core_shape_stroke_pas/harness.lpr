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
          if FnName = 'dash_odd_one' then
            OutObj.Add('ok', StrokeProbeDashOddOne)
          else if FnName = 'dash_solid_negative' then
            OutObj.Add('ok', StrokeProbeDashSolidNeg)
          else if FnName = 'miter_limit_nan' then
            OutObj.Add('ok', StrokeProbeMiterNaN)
          else if FnName = 'dash_offset_inf' then
            OutObj.Add('ok', StrokeProbeDashOffsetInf)
          else if FnName = 'cap_butt_area' then
            OutObj.Add('ok', StrokeProbeCapButtArea)
          else if FnName = 'cap_square_area' then
            OutObj.Add('ok', StrokeProbeCapSquareArea)
          else if FnName = 'dash_hit_on_off' then
            OutObj.Add('ok', StrokeProbeDashHits)
          else if FnName = 'zero_dot_butt_empty' then
            OutObj.Add('ok', StrokeProbeZeroDotButtTris)
          else if FnName = 'join_miter_tip' then
            OutObj.Add('ok', StrokeProbeJoinMiterTip)
          else if FnName = 'join_bevel_tip' then
            OutObj.Add('ok', StrokeProbeJoinBevelTip)
          else if FnName = 'join_area_order' then
            OutObj.Add('ok', StrokeProbeJoinAreaOrder)
          else if FnName = 'miter_limit_low' then
            OutObj.Add('ok', StrokeProbeMiterLimitLow)
          else if FnName = 'miter_clip_14' then
            OutObj.Add('ok', StrokeProbeMiterClip14)
          else if FnName = 'closed_miter_corner' then
            OutObj.Add('ok', StrokeProbeClosedMiterCorner)
          else if FnName = 'closed_dash_wrap' then
            OutObj.Add('ok', StrokeProbeClosedDashWrap)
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