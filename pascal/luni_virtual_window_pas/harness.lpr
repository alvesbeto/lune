program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I, StartRow, EndRow: Integer;
  Line, FnName, Pair: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  O, E: Single;
  OK: Boolean;

begin
  if ParamCount < 1 then
  begin
    WriteLn(StdErr, 'usage: harness <cases.jsonl>');
    Halt(2);
  end;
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
          if FnName = 'mounted_range' then
          begin
            VirtualRowsMountedRange(Args.Floats[0], Args.Floats[1], Args.Floats[2],
              Args.Integers[3], StartRow, EndRow);
            OutObj.Add('ok', Format('%d,%d', [StartRow, EndRow]));
          end
          else if FnName = 'mounted_range_o' then
          begin
            VirtualRowsMountedRange(Args.Floats[0], Args.Floats[1], Args.Floats[2],
              Args.Integers[3], Args.Floats[4], StartRow, EndRow);
            OutObj.Add('ok', Format('%d,%d', [StartRow, EndRow]));
          end
          else if FnName = 'before_h' then
            OutObj.Add('ok', Round(VirtualRowsBeforeHeight(Args.Integers[0], Args.Floats[1])))
          else if FnName = 'after_h' then
            OutObj.Add('ok', Round(VirtualRowsAfterHeight(Args.Integers[0], Args.Integers[1],
              Args.Floats[2])))
          else if FnName = 'total_h' then
            OutObj.Add('ok', Round(VirtualRowsTotalHeight(Args.Integers[0], Args.Floats[1])))
          else if FnName = 'clamp_result' then
          begin
            OK := ClampVirtualOverscan(Args.Floats[0], Args.Floats[1], O, E);
            if OK then
              OutObj.Add('ok', Format('%.4g|%.4g', [O, E]))
            else
              OutObj.Add('ok', 'invalid');
          end
          else if FnName = 'clamp_nan' then
          begin
            OK := ClampVirtualOverscan(Sqrt(-1), 0.25, O, E);
            if OK then
              OutObj.Add('ok', Format('%.4g|%.4g', [O, E]))
            else
              OutObj.Add('ok', 'invalid');
          end
          else
            raise Exception.Create('unknown fn: ' + FnName);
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