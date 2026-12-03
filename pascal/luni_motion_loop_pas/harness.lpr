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
  Tr: TLuniLoopTrack;
  OX, OY: Single;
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
          if FnName = 'opacity_wave' then
          begin
            Tr := LoopTrackNew(LoopOpacitySpec(2.0, 0.0, 0.25, 1.0), 0.0);
            OutObj.Add('ok', R4(LoopTrackSampleScalar(Tr, Args.Floats[0])));
          end
          else if FnName = 'scale_wave' then
          begin
            Tr := LoopTrackNew(LoopScaleSpec(1.0, 0.5, 0.75, 1.25), 0.0);
            OutObj.Add('ok', R4(LoopTrackSampleScalar(Tr, Args.Floats[0])));
          end
          else if FnName = 'rotation_turn' then
          begin
            Tr := LoopTrackNew(LoopRotationSpec(4.0), 0.0);
            OutObj.Add('ok', R4(LoopTrackSampleScalar(Tr, Args.Floats[0]) / Pi));
          end
          else if FnName = 'slide_finite' then
          begin
            Tr := LoopTrackNew(LoopSlideSpec(1.0, 0.0, 0.0, 100.0, 20.0, 2), 0.0);
            LoopTrackSampleSlide(Tr, Args.Floats[0], OX, OY);
            OutObj.Add('ok', R4(OX));
          end
          else if FnName = 'active_check' then
          begin
            Tr := LoopTrackNew(LoopSlideSpec(1.0, 0.0, 0.0, 10.0, 0.0, 1), 0.0);
            OutObj.Add('ok', LoopTrackActive(Tr, Args.Floats[0]));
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
