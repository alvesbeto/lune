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
  N: Integer;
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
          if FnName = 'parse_immediate_or_batched' then
          begin
            N := ParseImmediateOrBatched(Args.Strings[0]);
            OutObj.Add('ok', N);
          end
          else if FnName = 'pointer_dispatch_resolve' then
          begin
            B := PointerDispatchResolve(Args.Booleans[0], Args.Strings[1]);
            OutObj.Add('ok', B);
          end
          else if FnName = 'keyboard_dispatch_resolve' then
          begin
            B := KeyboardDispatchResolve(Args.Booleans[0], Args.Strings[1]);
            OutObj.Add('ok', B);
          end
          else if FnName = 'dispatch_default_ord' then
            OutObj.Add('ok', DispatchDefaultOrd)
          else if FnName = 'dispatch_from_parse' then
            OutObj.Add('ok', DispatchFromParse(Args.Booleans[0], Args.Integers[1]))
          else if FnName = 'dispatch_is_immediate' then
            OutObj.Add('ok', DispatchIsImmediateOrd(Args.Booleans[0]))
          else if FnName = 'should_redraw_after_polled_keys' then
            OutObj.Add('ok', ShouldRedrawAfterPolledKeys(Args.Booleans[0], Args.Booleans[1],
              Args.Booleans[2]))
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