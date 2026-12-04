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
  Tag: LongInt;
  PairAt: Double;
  PairX, PairY: Single;
  Rd, Db: Boolean;
  Mask: Integer;

  procedure PackRegionResult(ATag: Integer; ADrag, ADouble: Boolean);
  begin
  Mask := ATag + (Ord(ADrag) shl 4) + (Ord(ADouble) shl 8);
    OutObj.Add('ok', Mask);
  end;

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
          if FnName = 'titlebar_press_follows' then
          begin
            if TitlebarPressFollows(Args.Floats[0], Args.Floats[1], Args.Floats[2],
              Args.Floats[3], Args.Floats[4], Args.Floats[5], Args.Floats[6]) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'titlebar_past_drag_threshold' then
          begin
            if TitlebarPastDragThreshold(Args.Floats[0], Args.Floats[1], Args.Floats[2],
              Args.Floats[3]) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'titlebar_defer_mouse_drag' then
          begin
            if TitlebarDeferMouseDrag then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'titlebar_press_region' then
          begin
            Tag := Args.Integers[0];
            PairAt := Args.Floats[1];
            PairX := Args.Floats[2];
            PairY := Args.Floats[3];
            TitlebarPressRegion(Tag, PairAt, PairX, PairY, Args.Floats[4], Args.Floats[5],
              Args.Floats[6], Args.Floats[7], Args.Integers[8] <> 0, Rd, Db);
            PackRegionResult(Tag, Rd, Db);
          end
          else if FnName = 'titlebar_press_move' then
          begin
            Tag := Args.Integers[0];
            TitlebarPressMovePointer(Tag, Args.Floats[1], Args.Floats[2], Args.Floats[3],
              Args.Floats[4], Rd);
            if Rd then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'titlebar_press_release' then
          begin
            Tag := Args.Integers[0];
            TitlebarPressReleasePrimary(Tag);
            OutObj.Add('ok', Tag);
          end
          else if FnName = 'titlebar_press_clear' then
          begin
            Tag := Args.Integers[0];
            TitlebarPressClear(Tag);
            OutObj.Add('ok', Tag);
          end
          else if FnName = 'titlebar_sequence_double_tap' then
          begin
            Tag := ttpRest;
            PairAt := 0;
            PairX := 0;
            PairY := 0;
            TitlebarPressRegion(Tag, PairAt, PairX, PairY, 0.0, 250, 20,
              LUNI_TITLEBAR_DOUBLE_CLICK_INTERVAL, False, Rd, Db);
            TitlebarPressReleasePrimary(Tag);
            TitlebarPressRegion(Tag, PairAt, PairX, PairY, 0.15, 251, 20,
              LUNI_TITLEBAR_DOUBLE_CLICK_INTERVAL, False, Rd, Db);
            if Db then OutObj.Add('ok', 1) else OutObj.Add('ok', 0);
          end
          else if FnName = 'titlebar_sequence_deferred_drag' then
          begin
            Tag := ttpRest;
            PairAt := 0;
            PairX := 0;
            PairY := 0;
            TitlebarPressRegion(Tag, PairAt, PairX, PairY, 0.0, 100, 10,
              LUNI_TITLEBAR_DOUBLE_CLICK_INTERVAL, True, Rd, Db);
            Rd := False;
            TitlebarPressMovePointer(Tag, PairX, PairY, 110, 10, Rd);
            if Rd and (Tag = ttpHolding) then OutObj.Add('ok', 1) else OutObj.Add('ok', 0);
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