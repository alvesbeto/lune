unit luni_text_bidi;

{$mode objfpc}{$H+}

{ Port of crates/rune-text/src/direction.rs for Luni.
  Implements Direction/Flow enums, UTF-8 decoding, UAX #9 isolate-aware first-strong
  direction detection (rules P2/P3), and CR/LF paragraph boundary splitting.
  Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils;

type
  TLuniDirection = (ldLtr, ldRtl, ldAuto);
  TLuniFlow = (lfLtr, lfRtl);

  TParagraphRange = record
    StartIdx: Integer; { 1-based byte index }
    EndIdx: Integer;   { exclusive 1-based byte index }
  end;
  TParagraphRangeArray = array of TParagraphRange;

function DecodeUtf8At(const S: string; var ByteIdx: Integer): LongWord;
function IsRtlStrongCodePoint(CP: LongWord): Boolean;
function IsLtrStrongCodePoint(CP: LongWord): Boolean;
function FirstStrongDirection(const S: string; Across: Boolean; out HasStrong: Boolean): TLuniDirection;
function ResolveParagraphFlow(const S: string; Fallback: TLuniFlow): TLuniFlow;
function SplitParagraphRanges(const S: string): TParagraphRangeArray;
function DirectionIsRtl(Dir: TLuniDirection): Boolean;

implementation

function DecodeUtf8At(const S: string; var ByteIdx: Integer): LongWord;
var
  B0, B1, B2, B3: Byte;
  N: Integer;
begin
  N := Length(S);
  if ByteIdx > N then Exit(0);
  B0 := Ord(S[ByteIdx]);
  if B0 < $80 then
  begin
    Inc(ByteIdx);
    Exit(B0);
  end;
  if ((B0 and $E0) = $C0) and (ByteIdx + 1 <= N) then
  begin
    B1 := Ord(S[ByteIdx + 1]);
    Inc(ByteIdx, 2);
    Exit(((LongWord(B0 and $1F)) shl 6) or LongWord(B1 and $3F));
  end;
  if ((B0 and $F0) = $E0) and (ByteIdx + 2 <= N) then
  begin
    B1 := Ord(S[ByteIdx + 1]);
    B2 := Ord(S[ByteIdx + 2]);
    Inc(ByteIdx, 3);
    Exit(((LongWord(B0 and $0F)) shl 12) or (LongWord(B1 and $3F) shl 6) or LongWord(B2 and $3F));
  end;
  if ((B0 and $F8) = $F0) and (ByteIdx + 3 <= N) then
  begin
    B1 := Ord(S[ByteIdx + 1]);
    B2 := Ord(S[ByteIdx + 2]);
    B3 := Ord(S[ByteIdx + 3]);
    Inc(ByteIdx, 4);
    Exit(((LongWord(B0 and $07)) shl 18) or (LongWord(B1 and $3F) shl 12) or
         (LongWord(B2 and $3F) shl 6) or LongWord(B3 and $3F));
  end;
  Inc(ByteIdx);
  Result := $FFFD;
end;

function IsRtlStrongCodePoint(CP: LongWord): Boolean;
begin
  Result :=
    ((CP >= $0590) and (CP <= $05FF)) or { Hebrew }
    ((CP >= $0600) and (CP <= $06FF)) or { Arabic }
    ((CP >= $0700) and (CP <= $074F)) or { Syriac }
    ((CP >= $0750) and (CP <= $07BF)) or { Arabic Supplement & Thaana }
    ((CP >= $07C0) and (CP <= $07FF)) or { NKo }
    ((CP >= $0800) and (CP <= $08FF)) or { Samaritan / Mandaic / Arabic Extended }
    (CP = $200F) or                      { RLM }
    ((CP >= $FB1D) and (CP <= $FB4F)) or { Hebrew Presentation Forms }
    ((CP >= $FB50) and (CP <= $FDFF)) or { Arabic Presentation Forms-A }
    ((CP >= $FE70) and (CP <= $FEFF)) or { Arabic Presentation Forms-B }
    ((CP >= $10800) and (CP <= $10FFF)) or { Cypriot / Imperial Aramaic / etc. }
    ((CP >= $1E800) and (CP <= $1E95F));   { Mende / Adlam }
end;

function IsLtrStrongCodePoint(CP: LongWord): Boolean;
begin
  Result :=
    ((CP >= Ord('A')) and (CP <= Ord('Z'))) or
    ((CP >= Ord('a')) and (CP <= Ord('z'))) or
    ((CP >= $00C0) and (CP <= $02AF)) or { Latin Extended & IPA }
    ((CP >= $0370) and (CP <= $052F)) or { Greek & Cyrillic }
    ((CP >= $0900) and (CP <= $1FFF)) or { Indic / Georgian / Hangul Jamo / etc. }
    (CP = $200E) or                      { LRM }
    ((CP >= $3040) and (CP <= $9FFF)) or { Hiragana / Katakana / CJK }
    ((CP >= $AC00) and (CP <= $D7AF));   { Hangul Syllables }
end;

function FirstStrongDirection(const S: string; Across: Boolean; out HasStrong: Boolean): TLuniDirection;
var
  I, N, Isolates: Integer;
  CP: LongWord;
begin
  Result := ldLtr;
  HasStrong := False;
  I := 1;
  N := Length(S);
  Isolates := 0;

  while I <= N do
  begin
    CP := DecodeUtf8At(S, I);
    { U+2066 LRI, U+2067 RLI, U+2068 FSI }
    if (CP = $2066) or (CP = $2067) or (CP = $2068) then
      Inc(Isolates)
    else if CP = $2069 then { PDI }
    begin
      if Isolates > 0 then Dec(Isolates);
    end
    else if (CP = $0A) or (CP = $0D) or (CP = $2029) or (CP = $0085) then
    begin
      if Across then
        Isolates := 0
      else if Isolates = 0 then
        Exit;
    end
    else if Isolates = 0 then
    begin
      if IsRtlStrongCodePoint(CP) then
      begin
        HasStrong := True;
        Exit(ldRtl);
      end;
      if IsLtrStrongCodePoint(CP) then
      begin
        HasStrong := True;
        Exit(ldLtr);
      end;
    end;
  end;
end;

function ResolveParagraphFlow(const S: string; Fallback: TLuniFlow): TLuniFlow;
var
  HasStrong: Boolean;
  Dir: TLuniDirection;
begin
  Dir := FirstStrongDirection(S, False, HasStrong);
  if not HasStrong then Exit(Fallback);
  if Dir = ldRtl then Result := lfRtl else Result := lfLtr;
end;

function SplitParagraphRanges(const S: string): TParagraphRangeArray;
var
  I, N, StartPos, RLen: Integer;
  CP: LongWord;
  CharStart: Integer;
begin
  SetLength(Result, 0);
  N := Length(S);
  I := 1;
  StartPos := 1;
  while I <= N do
  begin
    CharStart := I;
    CP := DecodeUtf8At(S, I);
    if (CP = $0D) or (CP = $0A) or (CP = $2029) then
    begin
      if (CP = $0D) and (I <= N) and (Ord(S[I]) = $0A) then
        Inc(I);
      RLen := Length(Result);
      SetLength(Result, RLen + 1);
      Result[RLen].StartIdx := StartPos;
      Result[RLen].EndIdx := CharStart;
      StartPos := I;
    end;
  end;
  RLen := Length(Result);
  SetLength(Result, RLen + 1);
  Result[RLen].StartIdx := StartPos;
  Result[RLen].EndIdx := N + 1;
end;

function DirectionIsRtl(Dir: TLuniDirection): Boolean;
begin
  Result := Dir = ldRtl;
end;

end.
