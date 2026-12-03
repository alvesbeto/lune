program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function R4(V: Double): Double;
begin
  Result := Round(V * 10000.0) / 10000.0;
  if Abs(Result) < 1e-9 then Result := 0.0;
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  Tr: TKeyframeTrack;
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
          if FnName = 'kf_linear' then
          begin
            Tr := KeyframeTrackNew;
            KeyframeAddLinear(Tr, 100.0, 1.0);
            KeyframeAddLinear(Tr, 200.0, 1.0);
            OutObj.Add('ok', R4(KeyframeEvaluate(Tr, 0.0, Args.Floats[0])));
          end
          else if FnName = 'kf_move_delay' then
          begin
            Tr := KeyframeTrackNew;
            Tr.Delay := 0.5;
            KeyframeAddMove(Tr, 40.0);
            KeyframeAddLinear(Tr, 140.0, 1.0);
            OutObj.Add('ok', R4(KeyframeEvaluate(Tr, 0.0, Args.Floats[0])));
          end
          else if FnName = 'kf_cubic' then
          begin
            Tr := KeyframeTrackNew;
            KeyframeAddCubic(Tr, 100.0, 1.0);
            KeyframeAddCubic(Tr, 0.0, 1.0);
            OutObj.Add('ok', R4(KeyframeEvaluate(Tr, 0.0, Args.Floats[0])));
          end
          else if FnName = 'stagger' then
            OutObj.Add('ok', R4(StaggerDelay(Args.Integers[0], Args.Floats[1])));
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
