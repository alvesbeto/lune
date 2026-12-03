program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function R4(V: Double): Double;
begin
  Result := Round(V * 10000.0) / 10000.0;
  if Abs(Result) < 1e-9 then Result := 0.0;
end;

function MakeC(R, G, B, A: Single): TGradColor;
begin
  Result.R := R; Result.G := G; Result.B := B; Result.A := A;
end;

function VecToArr(const V: TGradVec4): TJSONArray;
begin
  Result := TJSONArray.Create;
  Result.Add(R4(V[0]));
  Result.Add(R4(V[1]));
  Result.Add(R4(V[2]));
  Result.Add(R4(V[3]));
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  G: TLuniGradient;
  V: TGradVec4;
  Stops: array[0..2] of TGradStop;
  OneStop: array[0..0] of TGradStop;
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
          if FnName = 'sample_to_top' then
          begin
            Stops[0].T := 0.0; Stops[0].Color := MakeC(1, 0, 0, 1);
            Stops[1].T := 0.5; Stops[1].Color := MakeC(0, 1, 0, 1);
            Stops[2].T := 1.0; Stops[2].Color := MakeC(0, 0, 1, 1);
            G := GradientLinear(0.0, Stops);
            V := GradientSampleBox(G, Args.Floats[0], Args.Floats[1], 10, 20, 100, 40, False);
            OutObj.Add('ok', VecToArr(V));
          end
          else if FnName = 'sample_horiz' then
          begin
            G := GradientHorizontal(MakeC(1, 0, 0, 1), MakeC(0, 0, 1, 1));
            V := GradientSampleBox(G, Args.Floats[0], Args.Floats[1], 10, 20, 100, 40, False);
            OutObj.Add('ok', VecToArr(V));
          end
          else if FnName = 'sample_mirror' then
          begin
            G := GradientHorizontal(MakeC(1, 0, 0, 1), MakeC(0, 0, 1, 1));
            GradientMirrorX(G);
            V := GradientSampleBox(G, Args.Floats[0], Args.Floats[1], 0, 0, 100, 20, False);
            OutObj.Add('ok', VecToArr(V));
          end
          else if FnName = 'sample_premul' then
          begin
            G := GradientHorizontal(MakeC(1, 0, 0, 1), MakeC(0, 0, 1, 0));
            V := GradientSample(G, Args.Floats[0], False);
            OutObj.Add('ok', VecToArr(V));
          end
          else if FnName = 'stop_count_empty' then
          begin
            OneStop[0].T := 0.3; OneStop[0].Color := MakeC(1, 0, 0, 1);
            G := GradientLinear(0.0, OneStop);
            OutObj.Add('ok', Length(G.Stops));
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
