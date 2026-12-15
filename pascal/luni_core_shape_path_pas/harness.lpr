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
          if FnName = 'polygon_replaces_move' then
            OutObj.Add('ok', PathProbePolygonReplaceMove)
          else if FnName = 'polygon_ignores_short' then
            OutObj.Add('ok', PathProbePolygonShort)
          else if FnName = 'polygon_two_islands' then
            OutObj.Add('ok', PathProbePolygonTwo)
          else if FnName = 'rotated_90' then
            OutObj.Add('ok', PathProbeRotated90)
          else if FnName = 'rotated_tiny_angle' then
            OutObj.Add('ok', PathProbeRotatedTiny)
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