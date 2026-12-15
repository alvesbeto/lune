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
        OutObj := TJSONObject.Create;
        try
          OutObj.Add('fn', FnName);
          if FnName = 'srgb_composite' then
            OutObj.Add('ok', ThemeProbeSrgbComposite)
          else if FnName = 'srgb_alpha' then
            OutObj.Add('ok', ThemeProbeSrgbResolvedAlpha)
          else if FnName = 'dark_border_authored' then
            OutObj.Add('ok', ThemeProbeDarkBorderAuthored)
          else if FnName = 'dark_border_linear' then
            OutObj.Add('ok', ThemeProbeDarkBorderLinear)
          else if FnName = 'light_border_authored' then
            OutObj.Add('ok', ThemeProbeLightBorderAuthored)
          else if FnName = 'for_blend_modes' then
            OutObj.Add('ok', Ord(ThemeProbeForBlendPreserves))
          else if FnName = 'blends_srgb_default' then
            OutObj.Add('ok', Ord(ThemeProbeBlendsSrgbDefault))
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