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
  D, D2: TDateValue;
  T: TTimeValue;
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
          if FnName = 'is_leap_year' then
            OutObj.Add('ok', CalIsLeapYear(Args.Integers[0]))
          else if FnName = 'days_in_month' then
            OutObj.Add('ok', CalDaysInMonth(Args.Integers[0], Byte(Args.Integers[1])))
          else if FnName = 'weekday_sun0' then
          begin
            DateValueNew(Args.Integers[0], Byte(Args.Integers[1]), Byte(Args.Integers[2]), D);
            OutObj.Add('ok', DateWeekdaySundayIndex(D));
          end
          else if FnName = 'add_days' then
          begin
            DateValueNew(Args.Integers[0], Byte(Args.Integers[1]), Byte(Args.Integers[2]), D);
            if DateAddDays(D, Args.Integers[3], D2) then OutObj.Add('ok', DateFormatYmd(D2))
            else OutObj.Add('ok', 'none');
          end
          else if FnName = 'add_months_clamped' then
          begin
            DateValueNew(Args.Integers[0], Byte(Args.Integers[1]), Byte(Args.Integers[2]), D);
            if DateAddMonthsClamped(D, Args.Integers[3], D2) then OutObj.Add('ok', DateFormatYmd(D2))
            else OutObj.Add('ok', 'none');
          end
          else if FnName = 'time_format12' then
          begin
            TimeValueNew(Byte(Args.Integers[0]), Byte(Args.Integers[1]), Byte(Args.Integers[2]), T);
            OutObj.Add('ok', TimeFormat12(T, Args.Booleans[3]));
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
