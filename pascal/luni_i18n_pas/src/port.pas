unit port;

{$mode objfpc}{$H+}

{ Differential port of crates/rune-i18n/src/format.rs + plural/locale helpers for Luni.
  Provides CLDR cardinal plural categories, locale integer/decimal formatting,
  conjunction/disjunction lists, and BCP-47 root fallback. }

interface

uses
  SysUtils, Math;

type
  TPluralCategory = (pcZero, pcOne, pcTwo, pcFew, pcMany, pcOther);

function PluralSuffix(C: TPluralCategory): string;
function CldrPluralCategory(const LocaleTag: string; Count: QWord): TPluralCategory;
function FormatLocaleInteger(const LocaleTag: string; N: Int64): string;
function FormatLocaleDecimal(const LocaleTag: string; N: Double; MaxFraction: Byte): string;
function FormatLocaleListAnd(const LocaleTag: string; const Items: array of string): string;
function FormatLocaleListOr(const LocaleTag: string; const Items: array of string): string;

implementation

function PrimaryLang(const Tag: string): string;
var
  S: string;
  P, I: Integer;
begin
  S := Trim(LowerCase(Tag));
  if S = '' then Exit('und');
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', '0'..'9', '-', '_']) then
      Exit('und');
  P := Pos('-', S);
  if P = 0 then P := Pos('_', S);
  if P > 0 then S := Copy(S, 1, P - 1);
  if (S = '') or (S = 'root') then Result := 'und' else Result := S;
end;

function PluralSuffix(C: TPluralCategory): string;
begin
  case C of
    pcZero:  Result := 'zero';
    pcOne:   Result := 'one';
    pcTwo:   Result := 'two';
    pcFew:   Result := 'few';
    pcMany:  Result := 'many';
    pcOther: Result := 'other';
  end;
end;

function CldrPluralCategory(const LocaleTag: string; Count: QWord): TPluralCategory;
var
  Lang: string;
  Mod10, Mod100: QWord;
begin
  Lang := PrimaryLang(LocaleTag);
  Mod10 := Count mod 10;
  Mod100 := Count mod 100;

  if (Lang = 'pt') or (Lang = 'fr') then
  begin
    if (Count = 0) or (Count = 1) then Exit(pcOne);
    Exit(pcOther);
  end;

  if (Lang = 'en') or (Lang = 'de') or (Lang = 'es') or (Lang = 'it') or (Lang = 'nl') then
  begin
    if Count = 1 then Exit(pcOne);
    Exit(pcOther);
  end;

  if Lang = 'pl' then
  begin
    if Count = 1 then Exit(pcOne);
    if (Mod10 >= 2) and (Mod10 <= 4) and ((Mod100 < 12) or (Mod100 > 14)) then Exit(pcFew);
    Exit(pcMany);
  end;

  if (Lang = 'ru') or (Lang = 'uk') then
  begin
    if (Mod10 = 1) and (Mod100 <> 11) then Exit(pcOne);
    if (Mod10 >= 2) and (Mod10 <= 4) and ((Mod100 < 12) or (Mod100 > 14)) then Exit(pcFew);
    Exit(pcMany);
  end;

  if Lang = 'ar' then
  begin
    if Count = 0 then Exit(pcZero);
    if Count = 1 then Exit(pcOne);
    if Count = 2 then Exit(pcTwo);
    if (Mod100 >= 3) and (Mod100 <= 10) then Exit(pcFew);
    if (Mod100 >= 11) and (Mod100 <= 99) then Exit(pcMany);
    Exit(pcOther);
  end;

  Result := pcOther;
end;

procedure LocaleSeparators(const LocaleTag: string; out GroupSep, DecSep: Char);
var
  Lang: string;
begin
  Lang := PrimaryLang(LocaleTag);
  if (Lang = 'de') or (Lang = 'pt') or (Lang = 'es') or (Lang = 'nl') or (Lang = 'it') then
  begin
    GroupSep := '.';
    DecSep := ',';
  end
  else if Lang = 'fr' then
  begin
    GroupSep := ' ';
    DecSep := ',';
  end
  else
  begin
    GroupSep := ',';
    DecSep := '.';
  end;
end;

function InsertGrouping(const Digits: string; Sep: Char): string;
var
  I, Cnt: Integer;
begin
  Result := '';
  Cnt := 0;
  for I := Length(Digits) downto 1 do
  begin
    if (Cnt > 0) and ((Cnt mod 3) = 0) then
      Result := Sep + Result;
    Result := Digits[I] + Result;
    Inc(Cnt);
  end;
end;

function FormatLocaleInteger(const LocaleTag: string; N: Int64): string;
var
  GroupSep, DecSep: Char;
  Neg: Boolean;
  AbsStr: string;
  Mag: QWord;
begin
  LocaleSeparators(LocaleTag, GroupSep, DecSep);
  if N = 0 then Exit('0');
  Neg := N < 0;
  if Neg then
  begin
    if N = Low(Int64) then Mag := QWord(High(Int64)) + 1
    else Mag := QWord(-N);
  end
  else
    Mag := QWord(N);
  AbsStr := IntToStr(Mag);
  Result := InsertGrouping(AbsStr, GroupSep);
  if Neg then Result := '-' + Result;
end;

function FormatLocaleDecimal(const LocaleTag: string; N: Double; MaxFraction: Byte): string;
var
  GroupSep, DecSep: Char;
  Neg: Boolean;
  Mag, Factor, Scaled, IntPart, FracPart: Double;
  I, TrimLen: Integer;
  IntDigits, FracStr: string;
begin
  if IsNan(N) then Exit('NaN');
  if IsInfinite(N) then
  begin
    if N < 0 then Exit('-inf') else Exit('inf');
  end;
  LocaleSeparators(LocaleTag, GroupSep, DecSep);
  Neg := N < 0.0;
  Mag := Abs(N);
  Factor := 1.0;
  for I := 1 to MaxFraction do Factor := Factor * 10.0;
  { Half away from zero }
  Scaled := Floor(Mag * Factor + 0.5 + 1e-9);
  IntPart := Int(Scaled / Factor);
  FracPart := Scaled - IntPart * Factor;
  IntDigits := FloatToStrF(IntPart, ffFixed, 18, 0);
  Result := InsertGrouping(IntDigits, GroupSep);
  if MaxFraction > 0 then
  begin
    FracStr := IntToStr(Round(FracPart));
    while Length(FracStr) < MaxFraction do
      FracStr := '0' + FracStr;
    TrimLen := Length(FracStr);
    while (TrimLen > 0) and (FracStr[TrimLen] = '0') do
      Dec(TrimLen);
    if TrimLen > 0 then
      Result := Result + DecSep + Copy(FracStr, 1, TrimLen);
  end;
  if Neg and (Result <> '0') then
    Result := '-' + Result;
end;

function FormatLocaleListAnd(const LocaleTag: string; const Items: array of string): string;
var
  Lang, Conj: string;
  N, I: Integer;
begin
  N := Length(Items);
  if N = 0 then Exit('');
  if N = 1 then Exit(Items[0]);
  Lang := PrimaryLang(LocaleTag);
  if Lang = 'de' then Conj := ' und '
  else if (Lang = 'pt') or (Lang = 'es') or (Lang = 'it') then Conj := ' e '
  else if Lang = 'fr' then Conj := ' et '
  else if Lang = 'und' then Conj := ', '
  else Conj := ' and ';

  if N = 2 then
    Exit(Items[0] + Conj + Items[1]);

  Result := Items[0];
  for I := 1 to N - 2 do
    Result := Result + ', ' + Items[I];
  if Lang = 'en' then
    Result := Result + ', and ' + Items[N - 1]
  else
    Result := Result + Conj + Items[N - 1];
end;

function FormatLocaleListOr(const LocaleTag: string; const Items: array of string): string;
var
  Lang, Disj: string;
  N, I: Integer;
begin
  N := Length(Items);
  if N = 0 then Exit('');
  if N = 1 then Exit(Items[0]);
  Lang := PrimaryLang(LocaleTag);
  if Lang = 'de' then Disj := ' oder '
  else if Lang = 'pt' then Disj := ' ou '
  else if Lang = 'es' then Disj := ' o '
  else if Lang = 'fr' then Disj := ' ou '
  else if Lang = 'und' then Disj := ', '
  else Disj := ' or ';

  if N = 2 then
    Exit(Items[0] + Disj + Items[1]);

  Result := Items[0];
  for I := 1 to N - 2 do
    Result := Result + ', ' + Items[I];
  if Lang = 'en' then
    Result := Result + ', or ' + Items[N - 1]
  else
    Result := Result + Disj + Items[N - 1];
end;

end.
