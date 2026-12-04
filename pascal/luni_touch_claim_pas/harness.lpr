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
  Args: TJSONArray;
  Parent: array[0..2] of Integer;
  HasDrag, CH, CV, Dis: array[0..2] of Boolean;

  procedure LoadTree3(Start: Integer);
  var
    K: Integer;
  begin
    for K := 0 to 2 do
    begin
      Parent[K] := Args.Integers[Start + K];
      HasDrag[K] := Args.Integers[Start + 3 + K] <> 0;
      CH[K] := Args.Integers[Start + 6 + K] <> 0;
      CV[K] := Args.Integers[Start + 9 + K] <> 0;
      Dis[K] := Args.Integers[Start + 12 + K] <> 0;
    end;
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
          if FnName = 'node_is_proper_ancestor' then
          begin
            Parent[0] := Args.Integers[2];
            Parent[1] := Args.Integers[3];
            Parent[2] := Args.Integers[4];
            if NodeIsProperAncestor(Args.Integers[0], Args.Integers[1], Parent) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'touch_drag_claim_3' then
          begin
            LoadTree3(3);
            J := TouchDragClaimResolve(Args.Integers[0], Args.Integers[1] <> 0,
              Args.Integers[2], Parent, HasDrag, CH, CV, Dis, 3);
            OutObj.Add('ok', J);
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