program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function RunMonotonicJumpBack: TJSONArray;
var
  M: TMonotonic;
  Arr: TJSONArray;
begin
  MonotonicInit(M);
  Arr := TJSONArray.Create;
  Arr.Add(MonotonicRead(M, 3500.0));
  Arr.Add(MonotonicRead(M, 2000.0));
  Arr.Add(MonotonicRead(M, 2016.0));
  Arr.Add(MonotonicRead(M, 2016.0));
  Arr.Add(MonotonicRead(M, 0.0 / 0.0));
  Arr.Add(MonotonicRead(M, 3016.0));
  Result := Arr;
end;

function RunInstantArithmetic: TJSONObject;
var
  A, B, C, Back: TPageInstant;
  Ok: Boolean;
begin
  A := PageInstantFromMs(1000.0);
  B := PageInstantAdd(A, 250.0);
  Result := TJSONObject.Create;
  Result.Add('b_minus_a', PageInstantSub(B, A));
  Result.Add('a_minus_b', PageInstantSub(A, B));
  Result.Add('checked_ab', PageInstantCmp(A, B) < 0);
  Back := PageInstantCheckedSubDuration(B, 250.0, Ok);
  Result.Add('rewind_ok', Ok and (Abs(Back.Ms - A.Ms) < 1e-9));
  Result.Add('cmp', PageInstantCmp(A, B));
  C := A;
  C := PageInstantAdd(C, 5.0);
  C := PageInstantAdd(C, -5.0);
  if Abs(C.Ms - A.Ms) > 1e-9 then
    Halt(1);
end;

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
          if FnName = 'monotonic_jump_back' then
            OutObj.Add('ok', RunMonotonicJumpBack)
          else if FnName = 'instant_arithmetic' then
            OutObj.Add('ok', RunInstantArithmetic)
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