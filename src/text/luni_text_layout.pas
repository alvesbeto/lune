unit luni_text_layout;

{$mode objfpc}{$H+}

{ Port of text line breaking, UTF-8 decoding, and layout measurement for Luni (rune-text). }

interface

uses
  SysUtils, Math;

type
  TCharAdvanceFn = function(CodePoint: LongWord; UserData: Pointer): Single;

  TTextLine = record
    Text: string;
    Width: Single;
  end;

  TTextLayoutResult = record
    Lines: array of TTextLine;
    Width: Single;
    Height: Single;
  end;

function NextUtf8CodePoint(const S: string; var Idx: Integer; out CP: LongWord): Boolean;
function MeasureTextLines(const Text: string; FixedAdvance, LineHeight, MaxWidth: Single;
  AdvanceFn: TCharAdvanceFn = nil; UserData: Pointer = nil): TTextLayoutResult;

implementation

function NextUtf8CodePoint(const S: string; var Idx: Integer; out CP: LongWord): Boolean;
var
  B0, B1, B2, B3: Byte;
  Len: Integer;
begin
  Len := Length(S);
  if (Idx < 1) or (Idx > Len) then
  begin
    CP := 0;
    Exit(False);
  end;
  B0 := Ord(S[Idx]);
  if B0 < $80 then
  begin
    CP := B0;
    Inc(Idx);
  end
  else if ((B0 and $E0) = $C0) and (Idx + 1 <= Len) then
  begin
    B1 := Ord(S[Idx + 1]);
    CP := ((B0 and $1F) shl 6) or (B1 and $3F);
    Inc(Idx, 2);
  end
  else if ((B0 and $F0) = $E0) and (Idx + 2 <= Len) then
  begin
    B1 := Ord(S[Idx + 1]);
    B2 := Ord(S[Idx + 2]);
    CP := ((B0 and $0F) shl 12) or ((B1 and $3F) shl 6) or (B2 and $3F);
    Inc(Idx, 3);
  end
  else if ((B0 and $F8) = $F0) and (Idx + 3 <= Len) then
  begin
    B1 := Ord(S[Idx + 1]);
    B2 := Ord(S[Idx + 2]);
    B3 := Ord(S[Idx + 3]);
    CP := ((B0 and $07) shl 18) or ((B1 and $3F) shl 12) or ((B2 and $3F) shl 6) or (B3 and $3F);
    Inc(Idx, 4);
  end
  else
  begin
    CP := B0;
    Inc(Idx);
  end;
  Result := True;
end;

function MeasureStringAdv(const S: string; FixedAdvance: Single; AdvanceFn: TCharAdvanceFn; UserData: Pointer): Single;
var
  Idx: Integer;
  CP: LongWord;
begin
  Result := 0.0;
  Idx := 1;
  while NextUtf8CodePoint(S, Idx, CP) do
  begin
    if Assigned(AdvanceFn) then
      Result := Result + AdvanceFn(CP, UserData)
    else
      Result := Result + FixedAdvance;
  end;
end;

procedure PushLine(var Res: TTextLayoutResult; const LineText: string; W: Single);
var
  N: Integer;
begin
  N := Length(Res.Lines);
  SetLength(Res.Lines, N + 1);
  Res.Lines[N].Text := LineText;
  Res.Lines[N].Width := W;
  if W > Res.Width then
    Res.Width := W;
end;

function MeasureTextLines(const Text: string; FixedAdvance, LineHeight, MaxWidth: Single;
  AdvanceFn: TCharAdvanceFn; UserData: Pointer): TTextLayoutResult;
var
  RawLines: TStringArray;
  RIdx, PosIdx, WordStart: Integer;
  Para, CurLine, WordStr: string;
  CandW, LineW, SpaceW: Single;
  HasMax: Boolean;
begin
  Result := Default(TTextLayoutResult);
  HasMax := MaxWidth > 0.0;
  if Text = '' then
  begin
    PushLine(Result, '', 0.0);
    Result.Height := LineHeight;
    Exit;
  end;

  RawLines := Text.Split([#10]);
  if Assigned(AdvanceFn) then
    SpaceW := AdvanceFn(Ord(' '), UserData)
  else
    SpaceW := FixedAdvance;

  for RIdx := 0 to High(RawLines) do
  begin
    Para := RawLines[RIdx];
    if (Length(Para) > 0) and (Para[Length(Para)] = #13) then
      SetLength(Para, Length(Para) - 1);

    if (not HasMax) or (Para = '') then
    begin
      PushLine(Result, Para, MeasureStringAdv(Para, FixedAdvance, AdvanceFn, UserData));
      Continue;
    end;

    CurLine := '';
    LineW := 0.0;
    PosIdx := 1;
    while PosIdx <= Length(Para) do
    begin
      while (PosIdx <= Length(Para)) and (Para[PosIdx] = ' ') do
        Inc(PosIdx);
      if PosIdx > Length(Para) then Break;

      WordStart := PosIdx;
      while (PosIdx <= Length(Para)) and (Para[PosIdx] <> ' ') do
        Inc(PosIdx);
      WordStr := Copy(Para, WordStart, PosIdx - WordStart);
      CandW := MeasureStringAdv(WordStr, FixedAdvance, AdvanceFn, UserData);

      if CurLine = '' then
      begin
        CurLine := WordStr;
        LineW := CandW;
      end
      else if (LineW + SpaceW + CandW) <= MaxWidth + 0.001 then
      begin
        CurLine := CurLine + ' ' + WordStr;
        LineW := LineW + SpaceW + CandW;
      end
      else
      begin
        PushLine(Result, CurLine, LineW);
        CurLine := WordStr;
        LineW := CandW;
      end;
    end;

    if (CurLine <> '') or (Length(Result.Lines) = 0) then
      PushLine(Result, CurLine, LineW);
  end;

  Result.Height := Length(Result.Lines) * LineHeight;
end;

end.
