program harness;

{$mode objfpc}{$H+}{$codepage utf8}

uses
  cwstring, SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I: Integer;
  Line, FnName, S: string;
  Across, HasStrong: Boolean;
  Data: TJSONData;
  Obj, OutObj, OkObj: TJSONObject;
  Args: TJSONArray;
  Dir: TLuniDirection;
  Ranges: TParagraphRangeArray;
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
          OkObj := TJSONObject.Create;
          if FnName = 'first_strong' then
          begin
            S := UTF8Encode(Args.Items[0].AsUnicodeString);
            Across := Args.Booleans[1];
            Dir := FirstStrongDirection(S, Across, HasStrong);
            OkObj.Add('has_strong', HasStrong);
            if Dir = ldRtl then OkObj.Add('dir', 'rtl') else OkObj.Add('dir', 'ltr');
          end
          else if FnName = 'paragraphs' then
          begin
            Ranges := SplitParagraphRanges(Args.Strings[0]);
            OkObj.Add('count', Length(Ranges));
          end;
          OutObj.Add('ok', OkObj);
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
