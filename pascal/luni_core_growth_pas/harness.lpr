program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  Acc: TStringList;
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;

  function ArgF(const A: TJSONArray; Idx: Integer): Single;
  begin
    Result := (A.Items[Idx] as TJSONNumber).AsFloat;
  end;

begin
  if ParamCount < 1 then Halt(2);
  SL := TStringList.Create;
  Acc := TStringList.Create;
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
          if FnName = 'substeps' then
            OutObj.Add('ok', GrowthProbeSubsteps(ArgF(Args, 0)))
          else if FnName = 'grow_h' then
            OutObj.Add('ok', GrowthProbeHeight(ArgF(Args, 0), ArgF(Args, 1), Trunc(ArgF(Args, 2))))
          else if FnName = 'grow_final' then
            OutObj.Add('ok', GrowthProbeHeight(ArgF(Args, 0), ArgF(Args, 1), Trunc(2.0 * ArgF(Args, 0))))
          else if FnName = 'curve_delta' then
            OutObj.Add('ok', GrowthProbeCurveDelta(ArgF(Args, 0), ArgF(Args, 1)))
          else if FnName = 'streaming_climb_h' then
            OutObj.Add('ok', GrowthProbeStreamingClimbHeight)
          else if FnName = 'streaming_raw_rate' then
            OutObj.Add('ok', GrowthProbeStreamingRawRate)
          else
            Halt(1);
          Acc.Add(OutObj.AsJSON);
        finally
          OutObj.Free;
        end;
      finally
        Data.Free;
      end;
    end;
    if Acc.Count > 0 then Write(Acc.Text);
  finally
    Acc.Free;
    SL.Free;
  end;
end.