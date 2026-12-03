program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, Math, fpjson, jsonparser, port;

function R5(V: Double): Double;
var
  Scale: Double;
begin
  Scale := 100000.0;
  Result := Round(V * Scale) / Scale;
  if Abs(Result) < 1e-9 then
    Result := 0.0;
end;

function PresetByName(const S: string): TEasing;
begin
  if S = 'ease' then Exit(EasingEase);
  if S = 'ease_in' then Exit(EasingEaseIn);
  if S = 'ease_out' then Exit(EasingEaseOut);
  if S = 'ease_in_out' then Exit(EasingEaseInOut);
  if S = 'enter' then Exit(EasingEnter);
  if S = 'exit' then Exit(EasingExit);
  if S = 'overshoot' then Exit(EasingOvershoot);
  if S = 'draw_on' then Exit(EasingDrawOn);
  Result := EasingLinear;
end;

function PosByName(const S: string): TStepPosition;
begin
  if S = 'start' then Exit(spStart);
  if S = 'end' then Exit(spEnd);
  if S = 'none' then Exit(spNone);
  Result := spBoth;
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args, Arr: TJSONArray;
  E: TEasing;
  Y, Slope: Single;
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
          if FnName = 'eval' then
          begin
            E := PresetByName(Args.Strings[0]);
            Y := EasingEval(E, Args.Floats[1]);
            OutObj.Add('ok', R5(Y));
          end
          else if FnName = 'eval_with_slope' then
          begin
            E := PresetByName(Args.Strings[0]);
            Y := EasingEvalWithSlope(E, Args.Floats[1], Slope);
            Arr := TJSONArray.Create;
            Arr.Add(R5(Y));
            Arr.Add(R5(Slope));
            OutObj.Add('ok', Arr);
          end
          else if FnName = 'steps' then
          begin
            E := EasingSteps(Args.Integers[1], PosByName(Args.Strings[2]));
            Y := EasingEval(E, Args.Floats[0]);
            OutObj.Add('ok', R5(Y));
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
