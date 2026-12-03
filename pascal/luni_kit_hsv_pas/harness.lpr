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
  C, C2: THsv;
  OkHex: Boolean;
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
          if FnName = 'hex_roundtrip' then
          begin
            OkHex := HsvFromHex(Args.Strings[0], C);
            if OkHex then OutObj.Add('ok', HsvToHex(C))
            else OutObj.Add('ok', 'none');
          end
          else if FnName = 'hex_hue' then
          begin
            OkHex := HsvFromHex(Args.Strings[0], C);
            if OkHex then OutObj.Add('ok', Round(C.H * 100.0) / 100.0)
            else OutObj.Add('ok', -1.0);
          end
          else if FnName = 'keep_hue_h' then
          begin
            HsvFromHex(Args.Strings[0], C);
            C2 := HsvNew(Args.Floats[1], Args.Floats[2], Args.Floats[3]);
            OutObj.Add('ok', Round(HsvKeepHue(C, C2).H * 100.0) / 100.0);
          end
          else if FnName = 'srgb8_roundtrip' then
          begin
            C := HsvFromSrgb8(Byte(Args.Integers[0]), Byte(Args.Integers[1]), Byte(Args.Integers[2]));
            OutObj.Add('ok', HsvToHex(C));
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
