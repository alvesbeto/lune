program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function ArrToStrs(Arr: TJSONArray): TStringArray;
var
  K: Integer;
begin
  SetLength(Result, Arr.Count);
  for K := 0 to Arr.Count - 1 do
    Result[K] := Arr.Strings[K];
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  A, B: TStringArray;
  Ops: TDiffOpArray;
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
          if FnName = 'diff_summary' then
          begin
            A := ArrToStrs(Args.Arrays[0]);
            B := ArrToStrs(Args.Arrays[1]);
            Ops := ComputeMyersDiff(A, B);
            OutObj.Add('ok', FormatMyersSummary(Ops));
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
