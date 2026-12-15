program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj, Res: TJSONObject;
  Args: TJSONArray;
  K: TCellKey;
  Encoded: QWord;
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
          if FnName = 'cell_key_pack' then
          begin
            K.Slot := Args.Integers[0];
            K.Generation := Args.Integers[1];
            OutObj.Add('ok', PackCellKey(K));
          end
          else if FnName = 'cell_key_unpack' then
          begin
            K := UnpackCellKey(QWord(Trunc(Args.Items[0].AsFloat)));
            Res := TJSONObject.Create;
            Res.Add('slot', K.Slot);
            Res.Add('generation', K.Generation);
            OutObj.Add('ok', Res);
          end
          else if FnName = 'key_slot' then
            OutObj.Add('ok', KeySlot(QWord(Trunc(Args.Items[0].AsFloat))))
          else if FnName = 'key_version' then
            OutObj.Add('ok', KeyVersion(QWord(Trunc(Args.Items[0].AsFloat))))
          else if FnName = 'key_version_with_dead' then
            OutObj.Add('ok', KeyVersionStripDeadBit)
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