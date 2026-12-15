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
  if ParamCount < 1 then
    Halt(2);
  SL := TStringList.Create;
  Acc := TStringList.Create;
  try
    SL.LoadFromFile(ParamStr(1));
    for I := 0 to SL.Count - 1 do
    begin
      Line := Trim(SL[I]);
      if Line = '' then
        Continue;
      Data := GetJSON(Line);
      try
        Obj := TJSONObject(Data);
        FnName := Obj.Strings['fn'];
        Args := Obj.Arrays['args'];
        OutObj := TJSONObject.Create;
        try
          OutObj.Add('fn', FnName);
          if FnName = 'tau_rate' then
            OutObj.Add('ok', PACE_TAU_RATE)
          else if FnName = 'c_base' then
            OutObj.Add('ok', PACE_C_BASE)
          else if FnName = 'v_max' then
            OutObj.Add('ok', PACE_V_MAX)
          else if FnName = 'climb_speed' then
            OutObj.Add('ok', GrowPaceClimbSpeedAt(ArgF(Args, 0), ArgF(Args, 1)))
          else if FnName = 'steady_climb_no_chatter' then
            OutObj.Add('ok', GrowPaceProbeSteadyClimbNoChatter)
          else if FnName = 'climb_noop_on_rest' then
            OutObj.Add('ok', GrowPaceProbeClimbNoopOnRest)
          else if FnName = 'streaming_starts_climbing' then
            OutObj.Add('ok', GrowPaceProbeStreamingStartsClimbing)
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
    if Acc.Count > 0 then
      Write(Acc.Text);
  finally
    Acc.Free;
    SL.Free;
  end;
end.