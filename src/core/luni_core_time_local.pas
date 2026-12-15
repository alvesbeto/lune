unit luni_core_time_local;

{$mode objfpc}{$H+}

{ Wall-clock field split from crates/rune-core/src/time/local.rs (LocalTime::at_offset). }

interface

type
  TLocalTime = record
    Year: Integer;
    Month, Day, Hour, Minute, Second: Integer;
    OffsetSec: Integer;
  end;

function LocalTimeAtOffset(EpochMs: Int64; OffsetSec: Integer): TLocalTime;

implementation

function DivEuclid64(A, B: Int64): Int64;
begin
  Result := A div B;
  if (A mod B) <> 0 then
    if (A < 0) xor (B < 0) then Dec(Result);
end;

function RemEuclid64(A, B: Int64): Int64;
begin
  Result := A mod B;
  if Result < 0 then Result := Result + B;
end;

function LocalTimeAtOffset(EpochMs: Int64; OffsetSec: Integer): TLocalTime;
var
  Secs, Days, Sod, Z, Era, Doe, Yoe, Doy, Mp, Month, Year: Int64;
begin
  Secs := DivEuclid64(EpochMs, 1000) + OffsetSec;
  Days := DivEuclid64(Secs, 86400);
  Sod := RemEuclid64(Secs, 86400);
  Z := Days + 719468;
  Era := Z div 146097;
  Doe := Z mod 146097;
  if Doe < 0 then Doe := Doe + 146097;
  Yoe := (Doe - Doe div 1460 + Doe div 36524 - Doe div 146096) div 365;
  Doy := Doe - (365 * Yoe + Yoe div 4 - Yoe div 100);
  Mp := (5 * Doy + 2) div 153;
  if Mp < 10 then
    Month := Mp + 3
  else
    Month := Mp - 9;
  if Month <= 2 then
    Year := Era * 400 + Yoe + 1
  else
    Year := Era * 400 + Yoe;
  Result.Year := Integer(Year);
  Result.Month := Integer(Month);
  Result.Day := Integer(Doy - (153 * Mp + 2) div 5 + 1);
  Result.Hour := Integer(Sod div 3600);
  Result.Minute := Integer((Sod mod 3600) div 60);
  Result.Second := Integer(Sod mod 60);
  Result.OffsetSec := OffsetSec;
end;

end.