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

function ParseAlign(const S: string): TImageAlign;
begin
  if S = 'start' then Exit(iaStart);
  if S = 'end' then Exit(iaEnd);
  Result := iaCenter;
end;

function ParseFit(const S: string): TSurfaceFit;
begin
  if S = 'fill' then Exit(sfFill);
  if (S = 'scale-down') or (S = 'scaledown') then Exit(sfScaleDown);
  Result := sfFit;
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args, Arr, NodeArr, SrcArr: TJSONArray;
  Node, RectOut: TRectF4;
  Place: TSurfacePlace;
  OW, OH: LongWord;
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
          if FnName = 'image_rect' then
          begin
            NodeArr := Args.Arrays[0];
            SrcArr := Args.Arrays[1];
            Node[0] := NodeArr.Floats[0]; Node[1] := NodeArr.Floats[1];
            Node[2] := NodeArr.Floats[2]; Node[3] := NodeArr.Floats[3];
            Place.AnchorX := ParseAlign(Args.Strings[3]);
            Place.AnchorY := ParseAlign(Args.Strings[4]);
            Place.Unscaled := Args.Booleans[5];
            RectOut := ImageRect(Node, SrcArr.Integers[0], SrcArr.Integers[1],
              ParseFit(Args.Strings[2]), Place);
            Arr := TJSONArray.Create;
            Arr.Add(R5(RectOut[0])); Arr.Add(R5(RectOut[1]));
            Arr.Add(R5(RectOut[2])); Arr.Add(R5(RectOut[3]));
            OutObj.Add('ok', Arr);
          end
          else if FnName = 'scaled_dimensions' then
          begin
            ScaledDimensions(Args.Integers[0], Args.Integers[1], Args.Integers[2], OW, OH);
            Arr := TJSONArray.Create;
            Arr.Add(Int64(OW));
            Arr.Add(Int64(OH));
            OutObj.Add('ok', Arr);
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
