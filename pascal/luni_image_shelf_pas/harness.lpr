program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function CoordArr(X, Y: LongWord): TJSONArray;
begin
  Result := TJSONArray.Create;
  Result.Add(Int64(X));
  Result.Add(Int64(Y));
end;

var
  SL: TStringList;
  I, J: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj, ResObj: TJSONObject;
  Args, RectsArr, CoordsArr, PairArr: TJSONArray;
  Sh: TShelves;
  X0, Y0, X1, Y1, X2, Y2: LongWord;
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
        Sh := TShelves.Create(Args.Integers[0]);
        try
          OutObj.Add('fn', FnName);
          ResObj := TJSONObject.Create;
          if FnName = 'alloc_seq' then
          begin
            RectsArr := Args.Arrays[1];
            CoordsArr := TJSONArray.Create;
            for J := 0 to RectsArr.Count - 1 do
            begin
              PairArr := RectsArr.Arrays[J];
              Sh.AllocShelf(PairArr.Integers[0], PairArr.Integers[1], X0, Y0);
              CoordsArr.Add(CoordArr(X0, Y0));
            end;
            ResObj.Add('coords', CoordsArr);
            ResObj.Add('used_rows', Int64(Sh.UsedRows));
          end
          else if FnName = 'alloc_free_coalesce' then
          begin
            Sh.AllocShelf(64, 32, X0, Y0);
            Sh.AllocShelf(64, 48, X1, Y1);
            Sh.FreeShelf(X0, Y0, 64);
            Sh.FreeShelf(X1, Y1, 64);
            Sh.AllocShelf(100, 24, X2, Y2);
            CoordsArr := TJSONArray.Create;
            CoordsArr.Add(CoordArr(X0, Y0));
            CoordsArr.Add(CoordArr(X1, Y1));
            CoordsArr.Add(CoordArr(X2, Y2));
            ResObj.Add('coords', CoordsArr);
            Sh.FreeShelf(X2, Y2, 100);
            ResObj.Add('used_rows_after_free', Int64(Sh.UsedRows));
          end
          else if FnName = 'tight_band_fit' then
          begin
            Sh.AllocShelf(32, 64, X0, Y0);
            Sh.AllocShelf(32, 16, X1, Y1);
            Sh.AllocShelf(32, 64, X2, Y2);
            CoordsArr := TJSONArray.Create;
            CoordsArr.Add(CoordArr(X0, Y0));
            CoordsArr.Add(CoordArr(X1, Y1));
            CoordsArr.Add(CoordArr(X2, Y2));
            ResObj.Add('coords', CoordsArr);
            ResObj.Add('used_rows', Int64(Sh.UsedRows));
          end;
          OutObj.Add('ok', ResObj);
          WriteLn(OutObj.AsJSON);
        finally
          Sh.Free;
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
