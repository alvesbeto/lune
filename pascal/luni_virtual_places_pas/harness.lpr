program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function SplitPipe(const S: string): TStringArray;
var
  Parts: TStringArray;
  I: Integer;
begin
  if S = '' then
    Exit(nil);
  Parts := S.Split(['|']);
  SetLength(Result, Length(Parts));
  for I := 0 to High(Parts) do
    Result[I] := Parts[I];
end;

function JoinPipe(const Keys: TStringArray): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Keys) do
  begin
    if I > 0 then Result := Result + '|';
    Result := Result + Keys[I];
  end;
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  Keys: TStringArray;
  P: TVirtualPlaces;
  Renamed: array[0..31] of TVirtualRename;
  RenamedCount, Idx, J: Integer;
  ForceHash: Boolean;
  HashFn: QWord;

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
          if FnName = 'dedupe_pipe' then
          begin
            Keys := SplitPipe(Args.Strings[0]);
            ForceHash := False;
            HashFn := 0;
            if Args.Count >= 2 then
              ForceHash := Args.Integers[1] <> 0;
            if Args.Count >= 3 then
              HashFn := QWord(Trunc(Args.Floats[2]));
            P := VirtualPlacesFromKeysDedupingHash(Keys, HashFn, ForceHash, Renamed, RenamedCount);
            try
              OutObj.Add('ok', JoinPipe(Keys));
            finally
              VirtualPlacesDone(P);
            end;
          end
          else if FnName = 'places_get' then
          begin
            Keys := SplitPipe(Args.Strings[0]);
            ForceHash := False;
            HashFn := 0;
            if Args.Count >= 3 then
              ForceHash := Args.Integers[2] <> 0;
            if Args.Count >= 4 then
              HashFn := QWord(Trunc(Args.Floats[3]));
            P := VirtualPlacesFromKeysDedupingHash(Keys, HashFn, ForceHash, Renamed, RenamedCount);
            try
              if ForceHash then
                Idx := VirtualPlacesGetHashed(P, Keys, Args.Strings[1], HashFn)
              else
                Idx := VirtualPlacesGet(P, Keys, Args.Strings[1]);
              OutObj.Add('ok', Idx);
            finally
              VirtualPlacesDone(P);
            end;
          end
          else if FnName = 'rename_count' then
          begin
            Keys := SplitPipe(Args.Strings[0]);
            P := VirtualPlacesFromKeysDedupingHash(Keys, 0, False, Renamed, RenamedCount);
            try
              OutObj.Add('ok', RenamedCount);
            finally
              VirtualPlacesDone(P);
            end;
          end
          else if FnName = 'anchor_delta' then
          begin
            OutObj.Add('ok', Round(VirtualAnchorDelta(Args.Integers[0] <> 0, Args.Floats[1],
              Args.Floats[2], Args.Floats[3])));
          end
          else if FnName = 'scroll_prepend' then
            OutObj.Add('ok', Round(VirtualScrollOffsetAfterPrepend(Args.Floats[0], Args.Floats[1],
              Args.Floats[2])))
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