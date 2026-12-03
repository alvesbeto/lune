program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I, J: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args, Arr: TJSONArray;
  Buf, Unpadded: TBytes;
  RowBytes, Height, PaddedRow, Y, K: LongWord;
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
          if FnName = 'padded_row_bytes' then
            OutObj.Add('ok', Int64(PaddedRowBytes(Args.Integers[0], Args.Integers[1])))
          else if FnName = 'next_cap_pow2' then
            OutObj.Add('ok', Int64(NextCapPow2(Args.Integers[0], Args.Integers[1])))
          else if FnName = 'unpad_rows' then
          begin
            RowBytes := Args.Integers[0];
            Height := Args.Integers[1];
            PaddedRow := Args.Integers[2];
            SetLength(Buf, Height * PaddedRow);
            FillChar(Buf[0], Length(Buf), 0);
            for Y := 0 to Height - 1 do
              for K := 0 to RowBytes - 1 do
                Buf[Y * PaddedRow + K] := Byte(Y * RowBytes + K + 1);
            Unpadded := UnpadRows(Buf, RowBytes, Height, PaddedRow);
            Arr := TJSONArray.Create;
            for J := 0 to High(Unpadded) do
              Arr.Add(Int64(Unpadded[J]));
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
