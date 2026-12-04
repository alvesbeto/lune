program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

type
  PKeyCtx = ^TKeyCtx;
  TKeyCtx = record
    Keys: TStringArray;
  end;

function KeyFromCtx(S: Pointer; Index: Integer): string;
begin
  Result := PKeyCtx(S)^.Keys[Index];
end;

procedure LoadKeys(Args: TJSONArray; var Keys: TStringArray);
var
  I: Integer;
begin
  SetLength(Keys, Args.Count);
  for I := 0 to Args.Count - 1 do
    Keys[I] := Args.Strings[I];
end;

var
  SL: TStringList;
  I, I0, I1, I2, N, Mi: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  Keys, Cached, Tail: TStringArray;
  Ctx: TKeyCtx;
  NewCount: Integer;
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
        OutObj := TJSONObject.Create;
        try
          OutObj.Add('fn', FnName);
          if FnName = 'probe_count' then
          begin
            Args := Obj.Arrays['args'];
            N := VirtualAppendProbeIndices(Args.Integers[0], I0, I1, I2);
            OutObj.Add('ok', N);
          end
          else if FnName = 'mismatch' then
          begin
            LoadKeys(Obj.Arrays['keys'], Cached);
            if Obj.Find('live') <> nil then
              LoadKeys(Obj.Arrays['live'], Ctx.Keys)
            else
              Ctx.Keys := Cached;
            Mi := VirtualAppendMismatchIndex(Cached, @Ctx, @KeyFromCtx);
            OutObj.Add('ok', Mi);
          end
          else if FnName = 'try_append' then
          begin
            LoadKeys(Obj.Arrays['keys'], Cached);
            NewCount := Obj.Integers['count'];
            if Obj.Find('tail') <> nil then
            begin
              LoadKeys(Obj.Arrays['tail'], Tail);
              Ctx.Keys := Cached;
              SetLength(Ctx.Keys, NewCount);
              for I0 := Length(Cached) to NewCount - 1 do
                Ctx.Keys[I0] := Tail[I0 - Length(Cached)];
            end
            else
            begin
              SetLength(Tail, NewCount);
              for I0 := 0 to NewCount - 1 do
                Tail[I0] := 'r' + IntToStr(I0);
              Ctx.Keys := Tail;
            end;
            OK := VirtualTryAppendKeys(Cached, NewCount, @Ctx, @KeyFromCtx);
            if OK then
              OutObj.Add('ok', Length(Cached))
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'try_append_dup' then
          begin
            LoadKeys(Obj.Arrays['keys'], Cached);
            NewCount := Obj.Integers['count'];
            LoadKeys(Obj.Arrays['tail'], Tail);
            Ctx.Keys := Cached;
            SetLength(Ctx.Keys, NewCount);
            for I0 := Length(Cached) to NewCount - 1 do
              Ctx.Keys[I0] := Tail[I0 - Length(Cached)];
            OK := VirtualTryAppendKeys(Cached, NewCount, @Ctx, @KeyFromCtx);
            if OK then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'try_append_mismatch' then
          begin
            LoadKeys(Obj.Arrays['keys'], Cached);
            NewCount := Obj.Integers['count'];
            LoadKeys(Obj.Arrays['tail'], Tail);
            Ctx.Keys := Tail;
            OK := VirtualTryAppendKeys(Cached, NewCount, @Ctx, @KeyFromCtx);
            if OK then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'rebuild_len' then
          begin
            NewCount := Obj.Integers['count'];
            LoadKeys(Obj.Arrays['keys'], Tail);
            Ctx.Keys := Tail;
            VirtualRebuildAllKeys(Cached, NewCount, @Ctx, @KeyFromCtx);
            OutObj.Add('ok', Length(Cached));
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