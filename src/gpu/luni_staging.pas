unit luni_staging;

{$mode objfpc}{$H+}

{ Port of crates/rune-staging/src/buffer.rs for Luni.
  Row alignment (256 bytes), power-of-two grow capacity, and unpad_rows. }

interface

uses
  SysUtils;

const
  COPY_BYTES_PER_ROW_ALIGNMENT = 256;

function PaddedRowBytes(Width, BytesPerPixel: LongWord): LongWord;
function NextCapPow2(CurrentCap, NeededCount: LongWord): LongWord;
function UnpadRows(const Data: array of Byte; RowBytes, Height, PaddedRow: LongWord): TBytes;

implementation

function PaddedRowBytes(Width, BytesPerPixel: LongWord): LongWord;
var
  Align, Raw, Padded, MaxAligned: QWord;
begin
  Align := COPY_BYTES_PER_ROW_ALIGNMENT;
  Raw := QWord(Width) * QWord(BytesPerPixel);
  if Raw = 0 then Exit(0);
  Padded := ((Raw + Align - 1) div Align) * Align;
  MaxAligned := (QWord(High(LongWord)) div Align) * Align;
  if Padded > MaxAligned then
    Result := LongWord(MaxAligned)
  else
    Result := LongWord(Padded);
end;

function NextCapPow2(CurrentCap, NeededCount: LongWord): LongWord;
var
  P: QWord;
begin
  if NeededCount <= CurrentCap then
    Exit(CurrentCap);
  P := 1;
  while (P < NeededCount) and (P <= QWord(High(LongWord))) do
    P := P shl 1;
  if P > QWord(High(LongWord)) then
    Result := NeededCount
  else
    Result := LongWord(P);
end;

function UnpadRows(const Data: array of Byte; RowBytes, Height, PaddedRow: LongWord): TBytes;
var
  Y, StartIdx, DstIdx, OutLen: LongWord;
begin
  SetLength(Result, 0);
  if (RowBytes = 0) or (Height = 0) then Exit;
  OutLen := 0;
  for Y := 0 to Height - 1 do
  begin
    StartIdx := Y * PaddedRow;
    if QWord(StartIdx) + QWord(RowBytes) > QWord(Length(Data)) then
      Break;
    DstIdx := OutLen;
    OutLen := OutLen + RowBytes;
    SetLength(Result, OutLen);
    Move(Data[StartIdx], Result[DstIdx], RowBytes);
  end;
end;

end.
