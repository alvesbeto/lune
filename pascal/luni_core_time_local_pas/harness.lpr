program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj, Res: TJSONObject;
  Args: TJSONArray;
  Lt: TLocalTime;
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
          if FnName = 'local_at_offset' then
          begin
            Lt := LocalTimeAtOffset(Trunc(Args.Items[0].AsFloat), Args.Integers[1]);
            Res := TJSONObject.Create;
            Res.Add('year', Lt.Year);
            Res.Add('month', Lt.Month);
            Res.Add('day', Lt.Day);
            Res.Add('hour', Lt.Hour);
            Res.Add('minute', Lt.Minute);
            Res.Add('second', Lt.Second);
            Res.Add('offset', Lt.OffsetSec);
            OutObj.Add('ok', Res);
          end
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