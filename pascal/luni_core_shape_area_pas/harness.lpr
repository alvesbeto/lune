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
          if FnName = 'land_even_odd_hole' then
            OutObj.Add('ok', AreaProbeLandEvenOdd)
          else if FnName = 'land_nonzero_lake' then
            OutObj.Add('ok', AreaProbeLandNonZeroLake)
          else if FnName = 'reversed_hole_nonzero' then
            OutObj.Add('ok', AreaProbeReversedHole)
          else if FnName = 'star_center_rules' then
            OutObj.Add('ok', AreaProbeStarCenter)
          else if FnName = 'short_contour_empty' then
            OutObj.Add('ok', AreaProbeShortEmpty)
          else if FnName = 'square_bounds' then
            OutObj.Add('ok', AreaProbeSquareBounds)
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