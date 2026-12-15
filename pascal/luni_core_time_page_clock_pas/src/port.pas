unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/time/page_clock.rs (Monotonic + Instant subset, native). }

interface

uses
  SysUtils, Math;

type
  TPageInstant = record
    Ms: Double;
  end;

  TMonotonic = record
    Last: Double;
    Offset: Double;
  end;

procedure MonotonicInit(out M: TMonotonic);
function MonotonicRead(var M: TMonotonic; SourceMs: Double): Double;

function PageInstantFromMs(Ms: Double): TPageInstant;
function PageInstantAdd(const I: TPageInstant; DtMs: Double): TPageInstant;
function PageInstantSub(const A, B: TPageInstant): Double;
function PageInstantCheckedSubDuration(const I: TPageInstant; DtMs: Double;
  out Ok: Boolean): TPageInstant;
function PageInstantCmp(const A, B: TPageInstant): Integer;

implementation

procedure MonotonicInit(out M: TMonotonic);
begin
  M.Last := 0.0;
  M.Offset := 0.0;
end;

function MonotonicRead(var M: TMonotonic; SourceMs: Double): Double;
var
  T: Double;
begin
  if IsNan(SourceMs) or IsInfinite(SourceMs) then
    Exit(M.Last);
  T := SourceMs + M.Offset;
  if T < M.Last then
    M.Offset := M.Last - SourceMs
  else
    M.Last := T;
  Result := M.Last;
end;

function PageInstantFromMs(Ms: Double): TPageInstant;
begin
  Result.Ms := Ms;
end;

function PageInstantAdd(const I: TPageInstant; DtMs: Double): TPageInstant;
begin
  Result.Ms := I.Ms + DtMs;
end;

function PageInstantSub(const A, B: TPageInstant): Double;
begin
  if A.Ms >= B.Ms then
    Result := A.Ms - B.Ms
  else
    Result := 0.0;
end;

function PageInstantCheckedSubDuration(const I: TPageInstant; DtMs: Double;
  out Ok: Boolean): TPageInstant;
begin
  if I.Ms >= DtMs then
  begin
    Ok := True;
    Result.Ms := I.Ms - DtMs;
  end
  else
  begin
    Ok := False;
    Result := I;
  end;
end;

function PageInstantCmp(const A, B: TPageInstant): Integer;
begin
  if A.Ms < B.Ms then Result := -1
  else if A.Ms > B.Ms then Result := 1
  else Result := 0;
end;

end.