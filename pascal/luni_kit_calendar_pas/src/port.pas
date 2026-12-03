unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-kit/src/controls/time_field/value.rs +
  date_picker/calendar.rs: proleptic Gregorian DateValue, TimeValue, and
  CalendarMonth arithmetic. Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils;

const
  CAL_MIN_YEAR = 1;
  CAL_MAX_YEAR = 9999;

type
  TDateValue = record
    Year: Integer;
    Month: Byte;
    Day: Byte;
  end;

  TTimeValue = record
    Hour: Byte;
    Minute: Byte;
    Second: Byte;
  end;

function CalIsLeapYear(Year: Integer): Boolean;
function CalDaysInMonth(Year: Integer; Month: Byte): Byte;
function DateValueNew(Year: Integer; Month, Day: Byte; out D: TDateValue): Boolean;
function DaysFromCivil(Year: Integer; Month, Day: Byte): Int64;
procedure CivilFromDays(Z: Int64; out Year: Integer; out Month, Day: Byte);
function DateWeekdaySundayIndex(const D: TDateValue): Byte; { 0=Sun..6=Sat }
function DateAddDays(const D: TDateValue; Delta: Integer; out OutD: TDateValue): Boolean;
function DateAddMonthsClamped(const D: TDateValue; Months: Integer; out OutD: TDateValue): Boolean;
function DateFormatYmd(const D: TDateValue): string;
function TimeValueNew(Hour, Minute, Second: Byte; out T: TTimeValue): Boolean;
function TimeFormat24(const T: TTimeValue; ShowSeconds: Boolean): string;
function TimeFormat12(const T: TTimeValue; ShowSeconds: Boolean): string;

implementation

function DivEuclid64(A, B: Int64): Int64; inline;
begin
  if A >= 0 then Result := A div B
  else Result := (A - B + 1) div B;
end;

function RemEuclid64(A, B: Int64): Int64; inline;
begin
  Result := A - DivEuclid64(A, B) * B;
end;

function CalIsLeapYear(Year: Integer): Boolean;
begin
  Result := ((Year mod 4 = 0) and (Year mod 100 <> 0)) or (Year mod 400 = 0);
end;

function CalDaysInMonth(Year: Integer; Month: Byte): Byte;
begin
  case Month of
    1, 3, 5, 7, 8, 10, 12: Result := 31;
    4, 6, 9, 11: Result := 30;
    2: if CalIsLeapYear(Year) then Result := 29 else Result := 28;
  else
    Result := 0;
  end;
end;

function DateValueNew(Year: Integer; Month, Day: Byte; out D: TDateValue): Boolean;
var
  MaxD: Byte;
begin
  D.Year := 1; D.Month := 1; D.Day := 1;
  if (Year < CAL_MIN_YEAR) or (Year > CAL_MAX_YEAR) then Exit(False);
  MaxD := CalDaysInMonth(Year, Month);
  if (MaxD = 0) or (Day < 1) or (Day > MaxD) then Exit(False);
  D.Year := Year; D.Month := Month; D.Day := Day;
  Result := True;
end;

function DaysFromCivil(Year: Integer; Month, Day: Byte): Int64;
var
  Y, M, Era, Yoe, Doy, Doe: Int64;
begin
  M := Month;
  Y := Year;
  if M <= 2 then Dec(Y);
  if Y >= 0 then Era := Y div 400 else Era := (Y - 399) div 400;
  Yoe := Y - Era * 400;
  if M > 2 then
    Doy := (153 * (M - 3) + 2) div 5 + Int64(Day) - 1
  else
    Doy := (153 * (M + 9) + 2) div 5 + Int64(Day) - 1;
  Doe := Yoe * 365 + (Yoe div 4) - (Yoe div 100) + Doy;
  Result := Era * 146097 + Doe - 719468;
end;

procedure CivilFromDays(Z: Int64; out Year: Integer; out Month, Day: Byte);
var
  ZZ, Era, Doe, Yoe, Y, Doy, Mp, D, M: Int64;
begin
  ZZ := Z + 719468;
  if ZZ >= 0 then Era := ZZ div 146097 else Era := (ZZ - 146096) div 146097;
  Doe := ZZ - Era * 146097;
  Yoe := (Doe - Doe div 1460 + Doe div 36524 - Doe div 146096) div 365;
  Y := Yoe + Era * 400;
  Doy := Doe - (365 * Yoe + Yoe div 4 - Yoe div 100);
  Mp := (5 * Doy + 2) div 153;
  D := Doy - (153 * Mp + 2) div 5 + 1;
  if Mp < 10 then M := Mp + 3 else M := Mp - 9;
  if M <= 2 then Inc(Y);
  Year := Integer(Y);
  Month := Byte(M);
  Day := Byte(D);
end;

function DateWeekdaySundayIndex(const D: TDateValue): Byte;
var
  Serial: Int64;
begin
  Serial := DaysFromCivil(D.Year, D.Month, D.Day);
  Result := Byte(RemEuclid64(Serial + 4, 7));
end;

function DateAddDays(const D: TDateValue; Delta: Integer; out OutD: TDateValue): Boolean;
var
  Serial: Int64;
  Y: Integer;
  M, Day: Byte;
begin
  Serial := DaysFromCivil(D.Year, D.Month, D.Day) + Int64(Delta);
  CivilFromDays(Serial, Y, M, Day);
  Result := DateValueNew(Y, M, Day, OutD);
end;

function DateAddMonthsClamped(const D: TDateValue; Months: Integer; out OutD: TDateValue): Boolean;
var
  Total, NextY: Int64;
  Y: Integer;
  M, MaxD, Day: Byte;
begin
  OutD := D;
  Total := Int64(D.Year) * 12 + Int64(D.Month - 1) + Int64(Months);
  NextY := DivEuclid64(Total, 12);
  if (NextY < CAL_MIN_YEAR) or (NextY > CAL_MAX_YEAR) then Exit(False);
  Y := Integer(NextY);
  M := Byte(RemEuclid64(Total, 12) + 1);
  MaxD := CalDaysInMonth(Y, M);
  if D.Day > MaxD then Day := MaxD else Day := D.Day;
  Result := DateValueNew(Y, M, Day, OutD);
end;

function DateFormatYmd(const D: TDateValue): string;
begin
  Result := Format('%.4d-%.2d-%.2d', [D.Year, D.Month, D.Day]);
end;

function TimeValueNew(Hour, Minute, Second: Byte; out T: TTimeValue): Boolean;
begin
  T.Hour := 0; T.Minute := 0; T.Second := 0;
  if (Hour < 24) and (Minute < 60) and (Second < 60) then
  begin
    T.Hour := Hour; T.Minute := Minute; T.Second := Second;
    Result := True;
  end
  else
    Result := False;
end;

function TimeFormat24(const T: TTimeValue; ShowSeconds: Boolean): string;
begin
  if ShowSeconds then
    Result := Format('%.2d:%.2d:%.2d', [T.Hour, T.Minute, T.Second])
  else
    Result := Format('%.2d:%.2d', [T.Hour, T.Minute]);
end;

function TimeFormat12(const T: TTimeValue; ShowSeconds: Boolean): string;
var
  H12: Byte;
  Period: string;
begin
  if T.Hour >= 12 then Period := 'PM' else Period := 'AM';
  H12 := T.Hour mod 12;
  if H12 = 0 then H12 := 12;
  if ShowSeconds then
    Result := Format('%.2d:%.2d:%.2d %s', [H12, T.Minute, T.Second, Period])
  else
    Result := Format('%.2d:%.2d %s', [H12, T.Minute, Period]);
end;

end.
