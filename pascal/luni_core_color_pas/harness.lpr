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
  if Abs(Result) < 1e-9 then
    Result := 0.0;
end;

function ColorToArr(const C: TColorLuni): TJSONArray;
begin
  Result := TJSONArray.Create;
  Result.Add(R5(C.R));
  Result.Add(R5(C.G));
  Result.Add(R5(C.B));
  Result.Add(R5(C.A));
end;

function ArrToColor(Arr: TJSONArray): TColorLuni;
begin
  Result := LuniRgba(Arr.Floats[0], Arr.Floats[1], Arr.Floats[2], Arr.Floats[3]);
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  C, C1, C2: TColorLuni;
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
          if FnName = 'oklcha' then
          begin
            C := Oklcha(Args.Floats[0], Args.Floats[1], Args.Floats[2], Args.Floats[3]);
            OutObj.Add('ok', ColorToArr(C));
          end
          else if FnName = 'to_hex' then
          begin
            C := ArrToColor(Args);
            OutObj.Add('ok', ColorToHex(C));
          end
          else if FnName = 'hex_parse' then
          begin
            if ColorHex(Args.Strings[0], C) then
              OutObj.Add('ok', ColorToArr(C))
            else
              OutObj.Add('ok', TJSONNull.Create);
          end
          else if FnName = 'mix' then
          begin
            C1 := ArrToColor(Args.Arrays[0]);
            C2 := ArrToColor(Args.Arrays[1]);
            C := ColorMix(C1, C2, Args.Floats[2]);
            OutObj.Add('ok', ColorToArr(C));
          end
          else if FnName = 'luminance' then
          begin
            C := ArrToColor(Args);
            OutObj.Add('ok', R5(ColorLuminance(C)));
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
