program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  B: Boolean;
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
          if FnName = 'apply_tx_clipboard' then
            OutObj.Add('ok', ApplyTxClipboard(Args.Strings[0], Args.Booleans[1], Args.Strings[2]))
          else if FnName = 'merge_tx_urgent' then
          begin
            B := MergeTxUrgent(Args.Booleans[0], Args.Booleans[1]);
            if B then OutObj.Add('ok', 1) else OutObj.Add('ok', 0);
          end
          else if FnName = 'merge_window_title' then
            OutObj.Add('ok', MergeWindowTitle(Args.Strings[0], Args.Strings[1], Args.Booleans[2]))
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