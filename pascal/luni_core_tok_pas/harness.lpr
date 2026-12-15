program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function R5(V: Double): Double;
begin
  Result := Round(V * 100000.0) / 100000.0;
  if Abs(Result) < 1e-9 then Result := 0.0;
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj, Res: TJSONObject;
  Args: TJSONArray;
  C: TColorLuni;
  S: TLuniTextStyle;
  Spring: TMotionSpring;
  Arr: TJSONArray;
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
          if FnName = 'line_px_body' then
            OutObj.Add('ok', TextStyleLinePx(TypeBody))
          else if FnName = 'line_px_small' then
            OutObj.Add('ok', TextStyleLinePx(TypeSmall))
          else if FnName = 'type_body' then
          begin
            S := TypeBody;
            Res := TJSONObject.Create;
            Res.Add('size', S.Size);
            Res.Add('weight', S.Weight);
            OutObj.Add('ok', Res);
          end
          else if FnName = 'motion_lead' then
          begin
            Spring := MotionLead;
            Res := TJSONObject.Create;
            Res.Add('stiffness', Spring.Stiffness);
            Res.Add('damping', Spring.Damping);
            OutObj.Add('ok', Res);
          end
          else if FnName = 'theme_bg_l' then
            OutObj.Add('ok', TokThemeBgL(Args.Integers[0] <> 0))
          else if FnName = 'accent_hue' then
            OutObj.Add('ok', TokAccentHue(Args.Integers[0], Args.Integers[1] <> 0))
          else if FnName = 'oklch_bg_dark' then
          begin
            C := Oklch(0.185, 0.004, 265.0);
            Arr := TJSONArray.Create;
            Arr.Add(R5(C.R));
            Arr.Add(R5(C.G));
            Arr.Add(R5(C.B));
            Arr.Add(R5(C.A));
            OutObj.Add('ok', Arr);
          end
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