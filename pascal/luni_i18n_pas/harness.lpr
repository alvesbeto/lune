program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I, K: Integer;
  Line, FnName, Tag: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args, Arr: TJSONArray;
  Items: array of string;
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
          Tag := Args.Strings[0];
          if FnName = 'plural' then
            OutObj.Add('ok', PluralSuffix(CldrPluralCategory(Tag, QWord(Args.Int64s[1]))))
          else if FnName = 'integer' then
            OutObj.Add('ok', FormatLocaleInteger(Tag, Args.Int64s[1]))
          else if FnName = 'decimal' then
            OutObj.Add('ok', FormatLocaleDecimal(Tag, Args.Floats[1], Args.Integers[2]))
          else if (FnName = 'list_and') or (FnName = 'list_or') then
          begin
            Arr := Args.Arrays[1];
            SetLength(Items, Arr.Count);
            for K := 0 to Arr.Count - 1 do
              Items[K] := Arr.Strings[K];
            if FnName = 'list_and' then
              OutObj.Add('ok', FormatLocaleListAnd(Tag, Items))
            else
              OutObj.Add('ok', FormatLocaleListOr(Tag, Items));
          end;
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
