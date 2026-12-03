program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function R4(V: Double): Double;
var
  Scale: Double;
begin
  Scale := 10000.0;
  Result := Round(V * Scale) / Scale;
  if Abs(Result) < 1e-9 then
    Result := 0.0;
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args, Arr: TJSONArray;
  S: TSpring;
  Pos, Vel: Single;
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
          if FnName = 'omega_zeta' then
          begin
            S := SpringNew(Args.Floats[0], Args.Floats[1]);
            Arr := TJSONArray.Create;
            Arr.Add(R4(SpringOmega(S)));
            Arr.Add(R4(SpringZeta(S)));
            OutObj.Add('ok', Arr);
          end
          else if FnName = 'sample' then
          begin
            S := SpringNew(Args.Floats[0], Args.Floats[1]);
            SpringSample(S, Args.Floats[2], Args.Floats[3], Args.Floats[4], Args.Floats[5], Pos, Vel);
            Arr := TJSONArray.Create;
            Arr.Add(R4(Pos));
            Arr.Add(R4(Vel));
            OutObj.Add('ok', Arr);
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
