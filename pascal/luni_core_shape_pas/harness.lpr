program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I, K, TotalPts: Integer;
  Line, FnName, SvgD: string;
  Data: TJSONData;
  Obj, OutObj, OkObj: TJSONObject;
  Args, ArrPts: TJSONArray;
  Pts: array of TPoint2f;
  Tris: TTriangleArray;
  SvgP: TSvgPath;
  OkFlag: Boolean;
  AreaSum, Scale: Double;
begin
  if ParamCount < 1 then Halt(2);
  Scale := 100.0;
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
          OkObj := TJSONObject.Create;
          if FnName = 'triangulate' then
          begin
            ArrPts := Args.Arrays[0];
            SetLength(Pts, ArrPts.Count div 2);
            for K := 0 to High(Pts) do
              Pts[K] := Pt2(ArrPts.Floats[K * 2], ArrPts.Floats[K * 2 + 1]);
            Tris := TriangulatePolygon(Pts);
            AreaSum := 0.0;
            for K := 0 to High(Tris) do
            begin
              AreaSum := AreaSum + Abs(
                (Pts[Tris[K].I1].X - Pts[Tris[K].I0].X) * (Pts[Tris[K].I2].Y - Pts[Tris[K].I0].Y) -
                (Pts[Tris[K].I1].Y - Pts[Tris[K].I0].Y) * (Pts[Tris[K].I2].X - Pts[Tris[K].I0].X)
              ) * 0.5;
            end;
            OkObj.Add('tri_count', Length(Tris));
            OkObj.Add('area', Round(AreaSum * Scale) / Scale);
          end
          else if FnName = 'parse_svg' then
          begin
            SvgD := Args.Strings[0];
            OkFlag := ParseSvgPath(SvgD, SvgP);
            TotalPts := 0;
            for K := 0 to High(SvgP.Subpaths) do
              TotalPts := TotalPts + Length(SvgP.Subpaths[K].Points);
            OkObj.Add('valid', OkFlag);
            OkObj.Add('subpaths', Length(SvgP.Subpaths));
            OkObj.Add('has_pts', TotalPts > 0);
          end;
          OutObj.Add('ok', OkObj);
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
