program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function RunTrackedWriteVersion: TJSONArray;
var
  T: TTrackedInt;
  Arr: TJSONArray;
begin
  T := TrackedIntNew(10);
  Arr := TJSONArray.Create;
  Arr.Add(TrackedIntVersion(T));
  TrackedIntSet(T, 20);
  Arr.Add(TrackedIntVersion(T));
  TrackedIntTouch(T);
  Arr.Add(TrackedIntVersion(T));
  Result := Arr;
end;

function RunRegionStaleAfterWrite: Boolean;
var
  T: TTrackedInt;
  Deps: TRegionDeps;
begin
  T := TrackedIntNew(10);
  BeginRegionRecord;
  TrackedIntGet(T);
  Deps := EndRegionRecord;
  if not RegionDepsUnchanged(Deps) then Exit(False);
  TrackedIntSet(T, 20);
  Result := not RegionDepsUnchanged(Deps);
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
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
        OutObj := TJSONObject.Create;
        try
          OutObj.Add('fn', FnName);
          if FnName = 'tracked_write_version' then
            OutObj.Add('ok', RunTrackedWriteVersion)
          else if FnName = 'region_stale_after_write' then
            OutObj.Add('ok', RunRegionStaleAfterWrite)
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