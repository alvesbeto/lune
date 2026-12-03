program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I, J: Integer;
  Line, FnName, S1, S2: string;
  Data: TJSONData;
  Obj, OutObj, ResObj: TJSONObject;
  Args: TJSONArray;
  Ed: TLuniTextEdit;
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
        Ed := TLuniTextEdit.Create('');
        try
          OutObj.Add('fn', FnName);
          ResObj := TJSONObject.Create;
          if FnName = 'insert_and_backspace' then
          begin
            Ed.SetText(Args.Strings[0]);
            Ed.InsertText(Args.Strings[1]);
            for J := 1 to Args.Integers[2] do
              Ed.Backspace;
            ResObj.Add('text', Ed.Text);
            ResObj.Add('caret', Ed.Focus);
          end
          else if FnName = 'undo_redo' then
          begin
            Ed.SetText(Args.Strings[0]);
            Ed.InsertText(Args.Strings[1]);
            Ed.InsertText(Args.Strings[2]);
            Ed.Undo;
            S1 := Ed.Text;
            Ed.Undo;
            S2 := Ed.Text;
            Ed.Redo;
            ResObj.Add('after_undo', S1);
            ResObj.Add('after_undo2', S2);
            ResObj.Add('after_redo', Ed.Text);
          end
          else if FnName = 'selection_replace' then
          begin
            Ed.SetText(Args.Strings[0]);
            Ed.Select(Args.Integers[1], Args.Integers[2]);
            Ed.InsertText(Args.Strings[3]);
            ResObj.Add('text', Ed.Text);
            ResObj.Add('caret', Ed.Focus);
          end
          else if FnName = 'utf8_caret' then
          begin
            Ed.SetText(Args.Strings[0]);
            Ed.Backspace;
            Ed.InsertText(Args.Strings[1]);
            ResObj.Add('text', Ed.Text);
            ResObj.Add('caret', Ed.Focus);
          end;
          OutObj.Add('ok', ResObj);
          WriteLn(OutObj.AsJSON);
        finally
          Ed.Free;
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
