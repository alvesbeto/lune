program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function R5(V: Double): Double;
var
  Scale: Double;
begin
  Scale := 100000.0;
  Result := Round(V * Scale) / Scale;
  if Abs(Result) < 1e-9 then Result := 0.0;
end;

var
  SL: TStringList;
  I, J: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj, ResObj: TJSONObject;
  Args, LinesArr: TJSONArray;
  Layout: TTextLayoutResult;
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
          if FnName = 'wrap_lines' then
          begin
            Layout := MeasureTextLines(Args.Strings[0], Args.Floats[1], Args.Floats[2], Args.Floats[3]);
            ResObj := TJSONObject.Create;
            LinesArr := TJSONArray.Create;
            for J := 0 to High(Layout.Lines) do
              LinesArr.Add(Layout.Lines[J].Text);
            ResObj.Add('lines', LinesArr);
            ResObj.Add('width', R5(Layout.Width));
            ResObj.Add('height', R5(Layout.Height));
            OutObj.Add('ok', ResObj);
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
