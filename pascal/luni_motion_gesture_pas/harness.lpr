program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function R5(V: Double): Double;
var
  Scale: Double;
begin
  Scale := 100000.0;
  Result := Round(V * Scale) / Scale;
  if Abs(Result) < 1e-9 then Result := 0.0;
end;

var
  SL: TStringList;
  I, K, Cnt: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  Tr: TVelocityTracker;
  T, Speed: Double;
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
          if FnName = 'project' then
            OutObj.Add('ok', R5(GestureProject(Args.Floats[0], Args.Floats[1], Args.Floats[2])))
          else if FnName = 'rubber_band' then
            OutObj.Add('ok', R5(RubberBand(Args.Floats[0], Args.Floats[1])))
          else if FnName = 'rubber_band_clamp' then
            OutObj.Add('ok', R5(RubberBandClamp(Args.Floats[0], Args.Floats[1], Args.Floats[2], Args.Floats[3])))
          else if FnName = 'velocity_tracker' then
          begin
            VelocityTrackerInit(Tr);
            Speed := Args.Floats[0];
            Cnt := Args.Integers[1];
            for K := 0 to Cnt - 1 do
            begin
              T := K / Double(120.0);
              VelocityTrackerAdd(Tr, T, Speed * T);
            end;
            OutObj.Add('ok', R5(VelocityTrackerVelocity(Tr)));
          end;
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
