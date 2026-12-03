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
  if Abs(Result) < 1e-9 then Result := 0.0;
end;

var
  SL: TStringList;
  I, K, Steps: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  L: TLiveFloat;
  G: TGrowTrack;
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
          if FnName = 'tween' then
            OutObj.Add('ok', R4(TweenLinearScalar(Args.Floats[0], Args.Floats[1], Args.Floats[2], Args.Floats[3])))
          else if FnName = 'live_smooth' then
          begin
            L := LiveFloatNew(Args.Floats[0], Args.Floats[2]);
            LiveFloatSet(L, Args.Floats[1]);
            Steps := Args.Integers[3];
            for K := 1 to Steps do
              LiveFloatStep(L, 1.0 / 60.0);
            OutObj.Add('ok', R4(LiveFloatGet(L)));
          end
          else if FnName = 'grow_step' then
          begin
            G := GrowTrackNew(Args.Floats[0]);
            GrowTrackRetarget(G, Args.Floats[1]);
            Steps := Args.Integers[2];
            for K := 1 to Steps do
              GrowTrackStep(G, 1.0 / 60.0, 0.32);
            OutObj.Add('ok', R4(G.Height));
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
